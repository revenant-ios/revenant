if (get_config("component") or "") ~= "" then
    return
end

local SOURCES = path.join(os.scriptdir(), "src")
local WARNINGS = {"-Wall", "-Wextra", "-Werror"}
local LIBRARIES = {"System", "objc", "CoreFoundation", "Foundation", "UIKit"}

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

    target("revenant-retarget")
        set_kind("binary")
        set_default(false)
        add_rules("revenant::daemon")
        set_languages("c11")
        add_cflags(WARNINGS)
        add_files("src/retarget.c", "src/watch.c", "src/support.c")
        add_frameworks("CoreFoundation")
        for _, name in ipairs(LIBRARIES) do
            add_deps(name .. "Gateway", name .. "Umbrella", {inherit = false})
        end
        set_values("revenant.control", "src/packaging/control")
        set_values("revenant.version", "1.0.0")
        on_config(function (target)
            local package = import("package", {rootdir = path.join(os.scriptdir(), "tools"), anonymous = true})
            target:set("values", "revenant.maintainer-scripts", package.maintainer_scripts(target))
        end)
        after_install(function (target)
            import("package", {rootdir = path.join(os.scriptdir(), "tools"), anonymous = true}).install(target)
        end)
    target_end()
end

host_program("reexport-host", {"src/reexport.c", "src/support.c"})
host_program("retarget-host", {"src/retarget.c", "src/watch.c", "src/support.c"})
    add_frameworks("CoreFoundation")
target_end()

if is_plat("iphoneos") and get_config("tests") == "device" then
    add_requires("revenant@emulator-guest", {alias = "emulator-guest"})
    add_requires("toolchain@emulator", {alias = "emulator"})

    target("gateway_boot")
        set_kind("phony")
        set_default(false)
        set_group("device")
        add_deps("reexport-host", "retarget-host")
        add_deps("revenant-retarget", {inherit = false})
        for _, name in ipairs(LIBRARIES) do
            add_deps(name .. "Gateway", name .. "Umbrella", {inherit = false})
        end
        add_packages("emulator-guest", "emulator", "ld64")
        add_tests("edited")
        add_tests("untouched")
        add_tests("installed")
        on_test(function (target, opt)
            local check = import("boot_test", {rootdir = path.join(os.scriptdir(), "tests"), anonymous = true})
            return check.passes(target, path.filename(opt.name))
        end)
    target_end()
end

if not is_plat("iphoneos") then
    target("gateway_retarget")
        set_kind("phony")
        set_default(false)
        add_deps("retarget-host")
        add_tests("system_apps")
        on_test(function (target)
            return import("retarget_test", {rootdir = path.join(os.scriptdir(), "tests"), anonymous = true}).passes(target)
        end)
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
