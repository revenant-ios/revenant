local programs = import("host_programs", {rootdir = path.join(os.projectdir(), "tests", "toolchain"), anonymous = true})

local UNSUPPORTED = {
    {file = "model_struct.swift", names = "@Model can only be applied to a class"},
    {file = "let_property.swift", names = "a let property is not supported by @Model"},
    {file = "observer_property.swift", names = "willSet and didSet are not supported"},
    {file = "attribute_outside_model.swift", names = "@Attribute can only be used on a property of a @Model class"},
    {file = "model_actor_class.swift", names = "@ModelActor can only be applied to an actor"},
}

local function port_module(root, scratch, macros, found)
    local built, errors = programs.swiftc(table.join({"-swift-version", "5", "-emit-library", "-static", "-parse-as-library",
        "-module-name", "SwiftData", "-o", path.join(scratch, "libSwiftData.a"),
        "-emit-module-path", path.join(scratch, "SwiftData.swiftmodule")}, macros,
        os.files(path.join(root, "frameworks", "Backports", "src", "SwiftData", "*.swift"))))
    if not built then
        table.insert(found, "the SwiftData module does not compile for the Mac: " .. errors)
    end
    return built
end

function failures(opt)
    local found = {}
    local project = import("core.project.project")
    local package = project.required_package("swift-data-macros")
    if not package then
        return {"the project does not require revenant@swift-data-macros"}
    end
    local root = path.absolute(os.projectdir())
    local samples = path.join(root, "frameworks", "Backports", "tests", "SwiftDataMacros")
    local scratch = path.join(root, ".cache", "scratch", "swift-macros", "host-test")
    os.rm(scratch)
    os.mkdir(scratch)
    local plugin = path.join(package:installdir(), "bin", "SwiftDataMacros")
    if not os.isfile(plugin) then
        return {"swift-data-macros installs no host plugin at " .. plugin}
    end
    local macros = {"-load-plugin-executable", plugin .. "#SwiftDataMacros"}
    local compared = {{name = "swift-data-macros", flags = macros}}
    if port_module(root, scratch, macros, found) then
        table.insert(compared, {name = "the port's SwiftData module",
                                flags = table.join({"-I", scratch, "-L", scratch, "-lSwiftData"}, macros)})
    end
    programs.same_output({framework = "SwiftData", scratch = scratch, sources = os.files(path.join(samples, "*.swift")),
                          programs = compared}, found)
    programs.refused("swift-data-macros", macros, samples, UNSUPPORTED, found)
    os.rm(scratch)
    return found
end
