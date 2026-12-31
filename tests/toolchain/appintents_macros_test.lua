local UNSUPPORTED = {
    {file = "computed_stored.swift", names = "@ComputedProperty is for a computed property"},
    {file = "computed_async.swift", names = "@ComputedProperty is for a synchronous getter"},
    {file = "deferred_stored.swift", names = "@DeferredProperty is for a computed property"},
    {file = "deferred_sync.swift", names = "@DeferredProperty is for an async getter"},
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
    local sources = {path.join(samples, "Entity.swift"), path.join(samples, "main.swift")}
    local built, errors = swiftc(table.join({"-o", ours, "-load-plugin-executable", plugin .. "#AppIntentsMacros"}, sources))
    if not built then
        table.insert(found, "the sample does not compile with appintents-macros: " .. errors)
        return
    end
    built, errors = swiftc(table.join({"-o", apple}, sources))
    if not built then
        table.insert(found, "the sample does not compile with Apple's AppIntents: " .. errors)
        return
    end
    local ran_ours, out_ours = try { function () return true, os.iorunv(ours) end, catch { function (e) return false, tostring(e) end } }
    local ran_apple, out_apple = try { function () return true, os.iorunv(apple) end, catch { function (e) return false, tostring(e) end } }
    if not ran_ours or not ran_apple then
        table.insert(found, "the sample does not run: ours " .. tostring(out_ours) .. ", Apple " .. tostring(out_apple))
        return
    end
    if out_ours ~= out_apple then
        table.insert(found, "the sample prints a different result with appintents-macros than with Apple's AppIntents:\n"
            .. "ours:\n" .. out_ours .. "Apple:\n" .. out_apple)
    end
end

local function unsupported(plugin, samples, found)
    for _, form in ipairs(UNSUPPORTED) do
        local refused, errors = swiftc({"-typecheck", "-parse-as-library", "-load-plugin-executable", plugin .. "#AppIntentsMacros",
                                        path.join(samples, "unsupported", form.file)})
        if refused then
            table.insert(found, form.file .. " compiles with appintents-macros, and it is a form the plugin does not support")
        elseif not errors:find(form.names, 1, true) then
            table.insert(found, form.file .. " is refused without naming the form (" .. form.names .. "): " .. errors)
        end
    end
end

function failures(opt)
    local found = {}
    local project = import("core.project.project")
    local package = project.required_package("appintents-macros")
    if not package then
        return {"the project does not require revenant@appintents-macros"}
    end
    local root = path.absolute(os.projectdir())
    local samples = path.join(root, "frameworks", "Backports", "tests", "AppIntentsMacros")
    local scratch = path.join(root, ".cache", "scratch", "swift-macros", "appintents-host-test")
    os.rm(scratch)
    os.mkdir(scratch)
    local plugin = path.join(package:installdir("bin"), "AppIntentsMacros")
    if not os.isfile(plugin) then
        return {"appintents-macros installs no host plugin at " .. plugin}
    end
    same_program(scratch, plugin, samples, found)
    unsupported(plugin, samples, found)
    os.rm(scratch)
    return found
end
