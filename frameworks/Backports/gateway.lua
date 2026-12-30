local SRC = path.join(os.scriptdir(), "src")
local FLAGS = {"-Wall", "-Wno-unguarded-availability-new", "-Wno-unguarded-availability", "-fmacro-prefix-map=" .. path.absolute(path.join(os.scriptdir(), "..", "..")) .. "/="}

local FRAMEWORKS = "/System/Library/Frameworks/"

local GATEWAYS = {
    {name = "System", folder = "libSystem", files = {"*.c|RevenantDispatchData.c"}, system = "/usr/lib/libSystem.B.dylib", frameworks = {}, links = {}},
    {name = "objc", folder = "libobjc", files = {"*.c"}, system = "/usr/lib/libobjc.A.dylib", frameworks = {}, links = {"objc"}},
    {name = "CoreFoundation", folder = "CoreFoundation", files = {"*.m"}, attach = true, system = FRAMEWORKS .. "CoreFoundation.framework/CoreFoundation",
     frameworks = {"Foundation", "CoreFoundation"}, links = {"objc"}},
    {name = "Foundation", folder = "Foundation", files = {"*.m", "*.c"}, attach = true, system = FRAMEWORKS .. "Foundation.framework/Foundation",
     frameworks = {"Foundation", "CoreFoundation", "SystemConfiguration", "CFNetwork"}, links = {"objc", "icucore", "sqlite3"}},
    {name = "UIKit", folder = "UIKit", files = {"*.m", "*.c"}, extra = {path.join(SRC, "libSystem", "RevenantVibration.m")}, attach = true,
     system = FRAMEWORKS .. "UIKit.framework/UIKit",
     frameworks = {"UIKit", "Foundation", "CFNetwork", "CoreGraphics", "QuartzCore", "MobileCoreServices", "ImageIO", "CoreLocation", "CoreText", "AudioToolbox"}, links = {"objc"}}
}

for _, gateway in ipairs(GATEWAYS) do
    target(gateway.name .. "Gateway")
        set_kind("shared")
        set_default(false)
        set_values("revenant.library", "shared")
        add_rules("revenant::apple-ios")
        set_optimize("smallest")
        set_symbols("none")
        add_defines("REVENANT_GATEWAY", "REVENANT_SYSTEM_IMAGE=\"" .. gateway.system .. "\"")
        add_cflags(FLAGS, "-fno-strict-aliasing", {force = true})
        add_mflags(FLAGS, "-fobjc-arc", {force = true})
        for _, pattern in ipairs(gateway.files) do
            add_files(path.join(SRC, gateway.folder, pattern))
        end
        for _, file in ipairs(gateway.extra or {}) do
            add_files(file)
        end
        if gateway.attach then
            add_files(path.join(SRC, "attach.c"), path.join(SRC, "setup.c"))
            add_shflags("-Wl,-rename_section,__DATA,__objc_catlist,__DATA,__port_catlist", {force = true})
        end
        add_deps("RevenantRelease")
        add_packages("apple-compat")
        add_syslinks(table.unpack(gateway.links))
        for _, framework in ipairs(gateway.frameworks) do
            add_shflags("-Wl,-weak_framework," .. framework, {force = true})
        end
        add_shflags("-install_name", "/usr/lib/revenant/lib" .. gateway.name .. "Gateway.dylib", "-Wl,-no_encryption", {force = true})
        on_config(function (target)
            local compat = target:pkg("apple-compat"):installdir()
            target:add("includedirs", path.join(compat, "include"), path.join(compat, "share", "apple-compat", "process-wide"))
        end)
        before_link(function (target)
            local exports = import("gateway_exports", {rootdir = path.join(os.scriptdir(), "tools"), anonymous = true})
            target:add("shflags", "-Wl,-exported_symbols_list," .. exports.write(target, gateway.system), {force = true})
        end)
end

for _, gateway in ipairs(GATEWAYS) do
    target(gateway.name .. "Umbrella")
        set_kind("shared")
        set_default(false)
        set_basename(gateway.name)
        set_prefixname("")
        set_extension("")
        set_values("revenant.library", "shared")
        add_rules("revenant::apple-ios")
        set_symbols("none")
        add_deps(gateway.name .. "Gateway", "RevenantRelease", {inherit = false})
        add_files(path.join(SRC, "umbrella.c"))
        add_shflags("-install_name", "/usr/lib/revenant/" .. gateway.name, "-Wl,-no_encryption", {force = true})
        before_link(function (target)
            local system = path.join(target:toolchain("apple-ios"):config("sdkdir"), (gateway.system:gsub("%.dylib$", "")) .. ".tbd")
            local stub = io.readfile(system)
            target:add("shflags", "-Wl,-current_version," .. (stub:match("\ncurrent%-version:%s*([%d.]+)") or "1.0"),
                       "-Wl,-compatibility_version," .. (stub:match("\ncompatibility%-version:%s*([%d.]+)") or "1.0"),
                       "-Wl,-reexport_library," .. system, "-Wl,-reexport_library," .. path.absolute(target:dep(gateway.name .. "Gateway"):targetfile()), {force = true})
        end)
end
