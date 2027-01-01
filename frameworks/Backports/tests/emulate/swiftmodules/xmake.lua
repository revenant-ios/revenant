set_project("emulateswiftmodules")
set_version("0.0.1")
local root = path.absolute(os.getenv("REVENANT_REPO") or path.join(os.scriptdir(), "../../../../.."))
set_config("apple_minimum", "6.0")
set_config("emulate", true)
includes(path.join(root, "pin.lua"))
if is_plat("iphoneos") then
    includes(path.join(root, "packages", "apple_sdk.lua"))
end
local MODULES = {"realityfoundation", "realitykit", "widgetkit"}
add_requires("revenant@backports", {alias = "backports", configs = {libraries = "SceneKitBackports,CoreSpotlightBackports,FoundationBackports"}})
add_requires("revenant@swift-runtime", {alias = "swift-runtime"})
add_requires("revenant@libcxx", {alias = "libcxx"})
for _, name in ipairs(MODULES) do
    add_requires("revenant@" .. name, {alias = name})
end
set_allowedplats("iphoneos")
set_allowedarchs("iphoneos|armv7")
set_defaultplat("iphoneos")
set_defaultarchs("iphoneos|armv7")

target("emulateswiftmodules")
    add_rules("revenant::daemon", "revenant::swift")
    add_files("main.swift")
    set_values("swift.cxx_interop", "off")
    set_values("swift.flags", "-disable-availability-checking")
    set_values("apple.platform_library", true)
    add_packages("backports", table.unpack(MODULES))
    set_values("revenant.libraries", "realityfoundation", "realitykit")
    add_frameworks("Foundation", "UIKit")
    set_values("revenant.version", "1.0")
    set_values("revenant.control", "control")
