local UNSUPPORTED = {
    {file = "model_struct.swift", names = "@Model can only be applied to a class"},
    {file = "let_property.swift", names = "a let property is not supported by @Model"},
    {file = "observer_property.swift", names = "willSet and didSet are not supported"},
    {file = "attribute_outside_model.swift", names = "@Attribute can only be used on a property of a @Model class"},
    {file = "model_actor_class.swift", names = "@ModelActor can only be applied to an actor"},
}

local function swiftc(args)
    return try { function ()
        return true, os.iorunv("xcrun", table.join({"swiftc"}, args))
    end, catch { function (errors)
        return false, tostring(errors)
    end } }
end

local function same_program(scratch, plugin, samples, found)
    local ours = path.join(scratch, "ours")
    local apple = path.join(scratch, "apple")
    local sources = {path.join(samples, "Model.swift"), path.join(samples, "main.swift")}
    local built, errors = swiftc(table.join({"-o", ours, "-load-plugin-executable", plugin .. "#SwiftDataMacros"}, sources))
    if not built then
        table.insert(found, "the sample does not compile with swift-data-macros: " .. errors)
        return
    end
    built, errors = swiftc(table.join({"-o", apple}, sources))
    if not built then
        table.insert(found, "the sample does not compile with Apple's SwiftData: " .. errors)
        return
    end
    local ran_ours, out_ours = try { function () return true, os.iorunv(ours) end, catch { function (e) return false, tostring(e) end } }
    local ran_apple, out_apple = try { function () return true, os.iorunv(apple) end, catch { function (e) return false, tostring(e) end } }
    if not ran_ours or not ran_apple then
        table.insert(found, "the sample does not run: ours " .. tostring(out_ours) .. ", Apple " .. tostring(out_apple))
        return
    end
    if out_ours ~= out_apple then
        table.insert(found, "the sample prints a different result with swift-data-macros than with Apple's SwiftData:\n"
            .. "ours:\n" .. out_ours .. "Apple:\n" .. out_apple)
    end
end

local function unsupported(plugin, samples, found)
    for _, form in ipairs(UNSUPPORTED) do
        local refused, errors = swiftc({"-typecheck", "-load-plugin-executable", plugin .. "#SwiftDataMacros",
                                        path.join(samples, "unsupported", form.file)})
        if refused then
            table.insert(found, form.file .. " compiles with swift-data-macros, and it is a form the plugin does not support")
        elseif not errors:find(form.names, 1, true) then
            table.insert(found, form.file .. " is refused without naming the form (" .. form.names .. "): " .. errors)
        end
    end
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
    local plugin = path.join(package:installdir("bin"), "SwiftDataMacros")
    if not os.isfile(plugin) then
        return {"swift-data-macros installs no host plugin at " .. plugin}
    end
    same_program(scratch, plugin, samples, found)
    unsupported(plugin, samples, found)
    os.rm(scratch)
    return found
end
