local UNSUPPORTED = {
    {file = "untyped_parameter.swift", names = "@Parameter needs a type annotation"},
    {file = "computed_parameter.swift", names = "@Parameter is for a stored property"},
    {file = "let_parameter.swift", names = "@Parameter is for a var"},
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
    local sources = {path.join(samples, "Tip.swift"), path.join(samples, "main.swift")}
    local built, errors = swiftc(table.join({"-o", ours, "-load-plugin-executable", plugin .. "#TipKitMacros"}, sources))
    if not built then
        table.insert(found, "the sample does not compile with tipkit-macros: " .. errors)
        return
    end
    built, errors = swiftc(table.join({"-o", apple}, sources))
    if not built then
        table.insert(found, "the sample does not compile with Apple's TipKit: " .. errors)
        return
    end
    local ran_ours, out_ours = try { function () return true, os.iorunv(ours) end, catch { function (e) return false, tostring(e) end } }
    local ran_apple, out_apple = try { function () return true, os.iorunv(apple) end, catch { function (e) return false, tostring(e) end } }
    if not ran_ours or not ran_apple then
        table.insert(found, "the sample does not run: ours " .. tostring(out_ours) .. ", Apple " .. tostring(out_apple))
        return
    end
    if out_ours ~= out_apple then
        table.insert(found, "the sample prints a different result with tipkit-macros than with Apple's TipKit:\n"
            .. "ours:\n" .. out_ours .. "Apple:\n" .. out_apple)
    end
end

local function unsupported(plugin, samples, found)
    for _, form in ipairs(UNSUPPORTED) do
        local refused, errors = swiftc({"-typecheck", "-load-plugin-executable", plugin .. "#TipKitMacros",
                                        path.join(samples, "unsupported", form.file)})
        if refused then
            table.insert(found, form.file .. " compiles with tipkit-macros, and it is a form the plugin does not support")
        elseif not errors:find(form.names, 1, true) then
            table.insert(found, form.file .. " is refused without naming the form (" .. form.names .. "): " .. errors)
        end
    end
end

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
    local plugin = path.join(package:installdir("bin"), "TipKitMacros")
    if not os.isfile(plugin) then
        return {"tipkit-macros installs no host plugin at " .. plugin}
    end
    same_program(scratch, plugin, samples, found)
    unsupported(plugin, samples, found)
    os.rm(scratch)
    return found
end
