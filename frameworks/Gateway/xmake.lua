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
    target("revenant-cache")
        set_kind("binary")
        set_default(false)
        add_rules("revenant::daemon")
        set_languages("c11")
        add_cflags(WARNINGS)
        add_files("src/*.c")
        remove_files("src/reexport.c")
    target_end()

    target("revenant-reexport")
        set_kind("binary")
        set_default(false)
        add_rules("revenant::daemon")
        set_languages("c11")
        add_cflags(WARNINGS)
        add_files("src/reexport.c", "src/support.c")
    target_end()
end

host_program("revenant-cache-host", {"src/*.c"})
    remove_files("src/reexport.c")
target_end()

if not is_plat("iphoneos") then
    host_program("gateway_exports", {"src/exports.c", "src/support.c", "tests/exports_test.c"})
        add_tests("lists")
    target_end()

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
else
    host_program("gateway_live", {"src/slides.c", "src/support.c", "tests/live.c"})
    target_end()

    host_program("gateway_verify", {"src/exports.c", "src/support.c", "tests/verify.c"})
    target_end()

    target("gateway_cache")
        set_kind("phony")
        set_default(false)
        set_group("device")
        add_deps("revenant-cache-host", "gateway_live", "gateway_verify", "SystemGateway", "CoreFoundationGateway", "FoundationGateway")
        for _, release in ipairs({"6.0", "6.1.3"}) do
            add_tests(release)
        end
        on_test(function (target, opt)
            local check = import("cache_test", {rootdir = path.join(os.scriptdir(), "tests"), anonymous = true})
            return check.passes(target, path.filename(opt.name))
        end)
    target_end()
end
