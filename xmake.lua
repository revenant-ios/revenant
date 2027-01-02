set_project("revenant")
set_xmakever("3.1.3")

add_rules("mode.release", "mode.debug")
add_rules("plugin.compile_commands.autoupdate", {outputdir = "build"})
set_defaultmode("release")

add_requireconfs("**.ninja", {override = true, kind = "binary", host = true, public = false})

option("component", {type = "string", default = "", showmenu = true,
                     description = "Configure only this component and what it needs, for example Backports or Combine; empty configures every component."})
option("apple_sdk", {type = "string", default = "", showmenu = true,
                     description = "The iPhoneOS SDK version, 16.4 or 26.2; empty takes 26.2, the one SDK every configure uses."})

local component = get_config("component")
local whole = component == ""

add_repositories("xmake-luals https://github.com/gabriel-andreescu/xmake-luals.git")
add_addons("xmake-luals 0.1.1")
includes("@addon/xmake-luals/luals")

option("tests", {type = "string", default = "host", values = {"host", "device"}, showmenu = true,
                 description = "Which tests are declared: host, the default, is what a host can run once the packages are installed; device adds the tests that need a device, an emulator image or firmware."})

option("emulate", {default = false, showmenu = true,
                   description = "Require the emulator, so that xmake emulate installs this project's packages into an emulated device and runs them there."})
option("emulate_firmware", {showmenu = true,
                            description = "The iphoneos-firmware package the emulator boots, as release+device, e.g. 6.1.3+iPhone4.1 (default: the firmware pinned for the architecture and apple_minimum)."})

set_config("apple_minimum", "6.0")
if has_config("emulate") and not is_plat("iphoneos") then
    print("error: --emulate declares its tests only for iphoneos, so on the host xmake test would run nothing and report success: configure with xmake f -P . -p iphoneos -a armv7 --tests=device, or drop --emulate")
    target("emulate-refused")
        set_kind("phony")
        set_default(false)
        on_load(function (target)
            raise("%s", "--emulate is refused on a host configuration, see the message above")
        end)
    target_end()
end
includes("pin.lua", "tests/emulate.lua")

if is_plat("iphoneos") then
    includes("packages/apple_sdk.lua")
    includes("frameworks/EmulatorGuest")
    if toolchain_ready() then
        includes(toolchain_path("src", "guest-memory"))
    end
    if whole then
        add_requires("revenant@swift-runtime", {alias = "swift-runtime"})
        add_requires("revenant@libcxx", {alias = "libcxx"})
    end
    add_requires("revenant@apple-compat", {alias = "apple-compat"})
end

if toolchain_ready() then
    includes("frameworks/Combine", "frameworks/SwiftUI", "frameworks/SwiftRuntime", "frameworks/AppleCompat", "frameworks/Backports", "frameworks/Gateway", "frameworks/WebKit")
    includes(toolchain_path("neon"), toolchain_path("src", "render-png"), "tests/toolchain")
end
if toolchain_ready() then
    on_config(function () import("revenant.binding", {anonymous = true}).check() end)
end
