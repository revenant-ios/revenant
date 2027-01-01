local programs = import("host_programs", {rootdir = path.join(os.projectdir(), "tests", "toolchain"), anonymous = true})

local UNSUPPORTED = {
    {file = "untyped_parameter.swift", names = "@Parameter needs a type annotation"},
    {file = "computed_parameter.swift", names = "@Parameter is for a stored property"},
    {file = "let_parameter.swift", names = "@Parameter is for a var"},
}

function failures(opt)
    local found = {}
    local project = import("core.project.project")
    local package = project.required_package("tipkit-macros")
    if not package then
        return {"the project does not require revenant@tipkit-macros"}
    end
    local root = path.absolute(os.projectdir())
    local samples = path.join(root, "frameworks", "Backports", "tests", "TipKitMacros")
    local scratch = path.join(root, ".cache", "scratch", "swift-macros", "tipkit-host-test")
    os.rm(scratch)
    os.mkdir(scratch)
    local plugin = path.join(package:installdir(), "bin", "TipKitMacros")
    if not os.isfile(plugin) then
        return {"tipkit-macros installs no host plugin at " .. plugin}
    end
    local macros = {"-load-plugin-executable", plugin .. "#TipKitMacros"}
    programs.same_output({framework = "TipKit", scratch = scratch, sources = os.files(path.join(samples, "*.swift")),
                          programs = {{name = "tipkit-macros", flags = macros}}}, found)
    programs.refused("tipkit-macros", macros, samples, UNSUPPORTED, found)
    os.rm(scratch)
    return found
end
