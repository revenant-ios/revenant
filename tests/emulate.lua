local PROJECT = path.directory(os.scriptdir())

function emulate_cases(name, folder, cases)
    if not is_plat("iphoneos") or get_config("tests") ~= "device" then
        return
    end
    target("emulate_" .. name)
        set_kind("phony")
        set_default(false)
        for _, case in ipairs(cases) do
            add_tests(case)
        end
        on_test(function (target, opt)
            local case = path.filename(opt.name)
            return os.execv(os.programfile(), {"l", "-P", PROJECT, path.join(folder, case, case .. ".lua")}, {curdir = PROJECT, try = true}) == 0
        end)
    target_end()
end
