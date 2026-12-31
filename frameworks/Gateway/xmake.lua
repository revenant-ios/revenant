if (get_config("component") or "") ~= "" then
    return
end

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

if is_plat("iphoneos") and backports_gateway_targets then
    rule("gateway.umbrella")
        add_deps("revenant::apple-ios")
        on_load(function (target)
            local name = target:name():gsub("Umbrella$", "")
            local stands_for = target:values("gateway.stands_for")
            local installed = target:values("gateway.in_ios_6") and "/usr/lib/revenant/" .. name or stands_for
            target:set("kind", "shared")
            target:set("default", false)
            target:set("filename", name)
            target:set("symbols", "none")
            target:add("files", path.join(os.scriptdir(), "src", "umbrella.c"))
            target:set("values", "gateway.install", installed)
            target:add("shflags", "-install_name", installed, "-Wl,-no_encryption", {force = true})
        end)
        on_config(function (target)
            for _, name in ipairs(table.wrap(target:get("deps"))) do
                target:add("values", "gateway.library", path.absolute(target:dep(name):targetfile()))
            end
            target:data_add("linkdepfiles", table.unpack(table.wrap(target:values("gateway.library"))))
            target:set("values", "revenant.platform", table.wrap(target:values("gateway.library")))
        end)
        before_link(function (target)
            import("umbrella", {rootdir = path.join(os.scriptdir(), "tools"), anonymous = true}).flags(target)
        end)
    rule_end()

    add_requires("revenant@swift-runtime", {alias = "swift-runtime"})
    add_requires("revenant@libcxx", {alias = "libcxx"})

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
        for _, name in ipairs(table.join(backports_gateway_targets(), "c++Umbrella")) do
            add_deps(name, {inherit = false})
        end
        add_packages("swift-runtime", "libcxx")
        add_ldflags("-Wl,-dead_strip_dylibs", {force = true})
        set_values("revenant.depends", "swift-runtime", "libcxx")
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

    target("c++Umbrella")
        add_rules("gateway.umbrella")
        add_packages("libcxx")
        set_values("gateway.stands_for", "/usr/lib/libc++.1.dylib")
        set_values("gateway.in_ios_6", true)
        set_values("gateway.precedes", true)
        on_config(function (target)
            local package = import("package", {rootdir = path.join(os.scriptdir(), "tools"), anonymous = true})
            target:set("values", "gateway.library", package.shared_library(target, "libcxx", "libc++.1.dylib").source)
        end)
    target_end()
end

host_program("reexport-host", {"src/reexport.c", "src/support.c"})
host_program("retarget-host", {"src/retarget.c", "src/watch.c", "src/support.c"})
    add_frameworks("CoreFoundation")
target_end()

if is_plat("iphoneos") and backports_gateway_targets and get_config("tests") == "device" then
    add_requires("revenant@emulator-guest", {alias = "emulator-guest"})
    add_requires("toolchain@emulator", {alias = "emulator"})

    target("GatewaySwiftProbe")
        set_kind("binary")
        set_default(false)
        add_rules("revenant::daemon", "revenant::swift")
        set_languages("c++20")
        add_files("tests/boot/swift/main.swift", "tests/boot/swift/number.cpp")
        add_values("swift.flags", "-disable-availability-checking", "-import-objc-header", path.join(os.scriptdir(), "tests", "boot", "swift", "number.h"))
        add_frameworks("Foundation", "UIKit")
    target_end()

    target("gateway_boot")
        set_kind("phony")
        set_default(false)
        set_group("device")
        add_deps("reexport-host", "retarget-host")
        add_deps("revenant-retarget", "GatewaySwiftProbe", {inherit = false})
        for _, name in ipairs(backports_gateway_targets()) do
            add_deps(name, {inherit = false})
        end
        add_packages("emulator-guest", "emulator", "ld64", "ldid")
        add_tests("edited")
        add_tests("untouched")
        add_tests("installed")
        add_tests("frameworks")
        add_tests("swift")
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

    target("gateway_owners")
        set_kind("phony")
        set_default(false)
        for _, release in ipairs({"6.0", "6.1.3"}) do
            add_tests(release)
        end
        on_test(function (target, opt)
            return import("owners_test", {rootdir = path.join(os.scriptdir(), "tests"), anonymous = true}).passes(target, path.filename(opt.name))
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
