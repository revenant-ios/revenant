local SOURCES = path.join(os.scriptdir(), "src")
local WARNINGS = {"-Wall", "-Wextra", "-Werror"}

local function host_program(name, files)
    target(name)
        set_kind("binary")
        set_default(false)
        set_plat("macosx")
        set_arch(os.arch())
        set_languages("c11")
        add_cflags(WARNINGS)
        add_includedirs(SOURCES)
        add_files(files)
end

if is_plat("iphoneos") then
    target("revenant-reexport")
        set_kind("binary")
        set_default(false)
        add_rules("revenant::daemon")
        set_languages("c11")
        add_cflags(WARNINGS)
        add_files("src/reexport.c", "src/support.c")
    target_end()
end

if not is_plat("iphoneos") then
    host_program("reexport-host", {"src/reexport.c", "src/support.c"})
    target_end()

    target("gateway_reexport")
        set_kind("phony")
        set_default(false)
        add_deps("reexport-host")
        for _, release in ipairs({"6.0", "6.1.3"}) do
            add_tests(release)
        end
        on_test(function (target, opt)
            local check = import("reexport_test", {rootdir = path.join(os.scriptdir(), "tests"), anonymous = true})
            return check.passes(target, path.filename(opt.name))
        end)
    target_end()
end
