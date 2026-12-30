if not is_plat("iphoneos") then
    return
end

includes("overlays.lua")
add_requires("revenant@boringssl", {alias = "boringssl"})

local SRC = path.directory(os.scriptdir())
local add_flags = overlay_flags()

add_requires("revenant@micro-ecc", {alias = "micro-ecc"})
add_requires("revenant@swift-crypto", {alias = "swift-crypto"})

local LOCALIZED_STRING = "import Foundation\npublic func probe() -> LocalizedStringResource { return LocalizedStringResource(\"\") }"

local APPINTENTS_PROBES = {
    {flag = "REVENANT_APPINTENTS_ATTRIBUTED_STRING",
     body = "import Foundation\npublic func probe() -> AttributedString { return AttributedString(\"x\") }"},
    {flag = "REVENANT_APPINTENTS_MEASUREMENT",
     body = "import Foundation\npublic func probe() -> Measurement { return Measurement(value: 1, unit: UnitLength.meters) }"},
    {flag = "REVENANT_APPINTENTS_RECURRENCE_RULE",
     body = "import Foundation\npublic func probe() -> Calendar.RecurrenceRule { return Calendar.RecurrenceRule(weekOfMonth: 1, weekOfYear: 2, month: 3, dayOfWeek: 4) }"}
}

local CORESPOTLIGHT = "import CoreSpotlight\npublic func probe() -> CSSearchableItem {\n"
    .. "    return CSSearchableItem(uniqueIdentifier: \"x\", domainIdentifier: nil, attributeSet: CSSearchableItemAttributeSet(contentType: \"public.item\"))\n}\n"
    .. "public func probeIndex() -> CSSearchableIndex { return CSSearchableIndex.default() }\n"

local SWIFT_DIR = os.scriptdir()
local OVERLAY_DIRS = {[SWIFT_DIR] = true, [path.join(SRC, "SwiftUIOverlays")] = true}

local UNDERLYING = {"-Xfrontend", "-import-underlying-module"}

swift_target("AppIntents", "static")
    add_frameworks("Foundation", "CoreFoundation")
    on_load(function (target)
        target:add("files", path.join(SRC, "AppIntents", "*.swift"))
    end)
    on_config(function (target)
        local swift = import("revenant.apple.swift", {anonymous = true})
        local flags = {}
        if swift.probe(target, LOCALIZED_STRING) then
            table.insert(flags, "-DREVENANT_APPINTENTS_CARRIES_LOCALIZED_STRING")
        end
        for _, probe in ipairs(APPINTENTS_PROBES) do
            if swift.probe(target, probe.body) then
                table.insert(flags, "-D" .. probe.flag)
            end
        end
        if swift.probe(target, CORESPOTLIGHT) then
            table.insert(flags, "-DREVENANT_APPINTENTS_CORESPOTLIGHT")
        end
        add_flags(target, flags)
    end)

swift_target("ActivityKit", "static")
    add_deps("AppIntents")
    add_frameworks("Foundation", "CoreFoundation")
    on_load(function (target)
        target:add("files", path.join(SRC, "ActivityKit", "*.swift"))
    end)
    on_config(function (target)
        local swift = import("revenant.apple.swift", {anonymous = true})
        if swift.probe(target, LOCALIZED_STRING) then
            add_flags(target, {"-DREVENANT_PLATFORM_LOCALIZED_STRING"})
        else
            add_flags(target, {"-DREVENANT_CARRIES_LOCALIZED_STRING"})
        end
    end)

swift_target("TipKit", "static")
    add_deps("AppIntents")
    add_frameworks("Foundation", "CoreFoundation")
    on_load(function (target)
        target:add("files", path.join(SRC, "TipKit", "*.swift"))
    end)
    on_config(function (target)
        local swift = import("revenant.apple.swift", {anonymous = true})
        if swift.probe(target, LOCALIZED_STRING) then
            add_flags(target, {"-DREVENANT_PLATFORM_LOCALIZED_STRING"})
        else
            add_flags(target, {"-DREVENANT_CARRIES_LOCALIZED_STRING"})
        end
    end)

swift_target("UniformTypeIdentifiers", "static")
    add_values("swift.flags", table.unpack(UNDERLYING))
    add_frameworks("Foundation", "CoreFoundation", "MobileCoreServices")
    on_load(function (target)
        target:add("files", path.join(SRC, "UniformTypeIdentifiers", "*.swift"))
    end)

local function open_gap(name, cause)
    before_build(function (target)
        local toolchain = target:toolchain("apple-ios")
        toolchain:load()
        raise("%s is not yet backported to iOS %s: %s; see the open gaps in frameworks/Backports/README.md", name, toolchain:config("deployment"), cause)
    end)
end

swift_target("WidgetKit", "static")
    add_deps("AppIntents", "ActivityKit")
    add_frameworks("Foundation", "CoreFoundation")
    on_load(function (target)
        target:add("files", path.join(SRC, "WidgetKit", "*.swift"))
    end)

swift_target("IOSurface", "static")
    on_load(function (target)
        target:add("files", path.join(SRC, "IOSurface", "*.swift"))
    end)

local function framework_overlay(name)
    swift_target(name, "static")
        add_values("swift.flags", table.unpack(UNDERLYING))
        on_load(function (target)
            target:add("files", path.join(SRC, name, "*.swift"))
        end)
    target_end()
end

framework_overlay("SceneKit")
framework_overlay("Vision")
framework_overlay("NaturalLanguage")
framework_overlay("PassKit")
framework_overlay("WebKit")
framework_overlay("Intents")

local function createml(name, folder, deps, flags)
    swift_target(name, "static")
        if #deps > 0 then
            add_deps(table.unpack(deps))
        end
        add_frameworks("Accelerate", "Foundation", "CoreFoundation")
        on_load(function (target)
            target:add("files", path.join(SRC, folder, "*.swift"))
        end)
        on_config(function (target)
            add_flags(target, flags or {})
        end)
    target_end()
end

createml("TabularData", "TabularData", {}, {})
createml("CoreML", "CoreML", {}, table.join(UNDERLYING, {"-import-objc-header", path.join(SRC, "CoreML", "RevenantCoreML.h")}))
createml("CreateMLComponents", "CreateMLComponents", {"TabularData", "CoreML"}, {})
createml("CreateML", "CreateML", {"CreateMLComponents", "TabularData", "CoreML"}, {})

swift_target("MusicKit", "static")
    add_packages("micro-ecc")
    add_frameworks("Foundation", "CoreGraphics")
    on_load(function (target)
        target:add("files", path.join(SRC, "MusicKit", "*.swift"))
        target:add("files", path.join(SRC, "MusicKit", "RevenantC.c"))
        target:add("includedirs", path.join(SRC, "MusicKit", "include"), {public = true})
        target:add("cflags", "-Os", "-fvisibility=hidden")
    end)
    on_config(function (target)
        add_flags(target, {"-import-objc-header", path.join(SRC, "MusicKit", "include", "MusicKitC.h"), "-I", path.join(SRC, "MusicKit", "include")})
    end)
    open_gap("MusicKit", "Catalog.swift uses URLComponents, which needs iOS 7, and URLQueryItem, which needs iOS 8")
    target_end()

swift_target("SwiftData", "static")
    add_frameworks("CoreData", "Foundation", "CoreFoundation")
    on_load(function (target)
        target:add("files", path.join(SRC, "SwiftData", "*.swift"))
    end)
    open_gap("SwiftData", "DefaultStore.swift imports FoundationEssentials, which the iOS 6 SDK does not provide")
    target_end()

local function generate_spatial(spatial, folder)
    return spatial.generate(path.join(SRC, "Spatial"), folder)
end

local FOUNDATION_LINKS = {"swiftDarwin", "swiftObjectiveC", "swiftDispatch", "swiftCoreFoundation", "swiftCoreGraphics", "swiftFoundation"}

swift_overlay("swiftRealityFoundation", "RealityFoundation", {concurrency = true, scenekit = true, minimum = "8.0",
    frameworks = {"Foundation", "CoreFoundation", "QuartzCore", "SceneKit"},
    links = table.join(FOUNDATION_LINKS, {"swiftQuartzCore"})})

swift_overlay("swiftRealityKit", "RealityKit", {concurrency = true, scenekit = true, minimum = "8.0", deps = {"swiftRealityFoundation"},
    frameworks = {"Foundation", "CoreFoundation", "QuartzCore", "SceneKit", "UIKit"},
    links = table.join(FOUNDATION_LINKS, {"swiftQuartzCore"})})

swift_overlay("swiftSpatial", "Spatial", {generate = generate_spatial})

swift_overlay("swiftCloudKit", "CloudKit", {underlying = true, frameworks = {"Foundation", "CoreLocation"}, stub = "cloudkit_stub"})

swift_overlay("swiftWeatherKit", "WeatherKit", {})

swift_overlay("swiftUniformTypeIdentifiers", "UniformTypeIdentifiers", {underlying = true, frameworks = {"MobileCoreServices"}, stub = "uti_stub"})

swift_overlay("swiftCryptoKit", "CryptoKit", {packages = {"swift-crypto"}})

swift_overlay("swiftNetwork", "Network", {frameworks = {"SystemConfiguration", "Security"}, cmodule = {"../TLS/RevenantTLS", "RevenantNetworkC"}, stub = "network_stub"})

swift_overlay("swiftStoreKit", "StoreKit", {concurrency = true, underlying = true, frameworks = {"UIKit", "Foundation"}})

swift_overlay("swiftAuthenticationServices", "AuthenticationServices/Updater", {concurrency = true, underlying = true, frameworks = {"Foundation"}})

target("swift_backports_tests")
    set_kind("phony")
    set_default(false)
    add_tests("oslock", "uikittraits", "uikitpointer", "uikitavailability", "availability", "metallowering", "translation", "iosurfaceswift", "coremlswift", "utiswift", "frameworkoverlay", "oslogprivacy", "cxxinterop", "linkname", "cfcast")
    on_test(function (target, opt)
        import("core.project.project")
        local scripts = {oslock = "os_lock_test.lua", uikittraits = "uikit_traits_test.lua", uikitpointer = "uikit_pointer_test.lua", uikitavailability = "uikit_availability_test.lua", availability = "availability_test.lua", metallowering = "metal_lowering_test.lua", translation = "translation_test.lua", iosurfaceswift = "iosurface_swift_test.lua", coremlswift = "coreml_swift_test.lua", utiswift = "uti_swift_test.lua", frameworkoverlay = "framework_overlay_test.lua", oslogprivacy = "os_log_privacy_test.lua", cfcast = "cf_cast_test.lua"}
        local name = path.filename(opt.name)
        if name == "cxxinterop" then
            local interoperable = {}
            for _, swift in pairs(project.targets()) do
                if swift ~= target and OVERLAY_DIRS[swift:scriptdir()] and table.wrap(swift:values("swift.cxx_interop"))[1] ~= "off" then
                    table.insert(interoperable, swift:name())
                end
            end
            table.sort(interoperable)
            if #interoperable > 0 then
                opt.errors = "built with C++ interoperability, which no module of a program for iOS 6 imports: " .. table.concat(interoperable, ", ")
            end
            return #interoperable == 0
        end
        if name == "linkname" then
            local unnamed = {}
            for _, swift in pairs(project.targets()) do
                if OVERLAY_DIRS[swift:scriptdir()] and swift:kind() == "static" then
                    local flags = table.wrap(swift:values("swift.flags"))
                    local named = false
                    for index, flag in ipairs(flags) do
                        named = named or (flag == "-module-link-name" and flags[index + 1] == swift:name())
                    end
                    if not named then
                        table.insert(unnamed, swift:name())
                    end
                end
            end
            table.sort(unnamed)
            if #unnamed > 0 then
                opt.errors = "built without -module-link-name, so a program that imports the module does not link its archive: " .. table.concat(unnamed, ", ")
            end
            return #unnamed == 0
        end
        local root = path.join(SRC, "..", "..", "..")
        local runtime = project.required_package("swift-runtime"):installdir()
        local compiler = path.join(project.required_package("swift"):installdir(), "bin", "swiftc")
        local folders = {}
        for _, package in ipairs({"swift-runtime", "swiftui", "combine"}) do
            local required = project.required_package(package)
            for _, folder in ipairs(required and table.wrap((required:envs() or {}).REVENANT_SWIFT_MODULES) or {}) do
                table.insert(folders, folder)
            end
        end
        local sdk = project.required_package("iphoneos-sdk")
        local ok = import("revenant.workspace", {anonymous = true}).task(target:name() .. "-" .. name, function ()
            return os.execv(os.programfile(), {"l", "-P", root, path.join(SRC, "..", "tests", scripts[name])},
                                {try = true, curdir = root, envs = {REVENANT_SWIFT_RUNTIME = runtime, REVENANT_SWIFT_COMPILER = compiler,
                                                                    REVENANT_GEN_SDK = import("revenant.apple.sdk", {anonymous = true}).folder(sdk:installdir(), sdk:version_str()),
                                                                    REVENANT_TEST_MODULES = table.concat(folders, ":")}})
        end)
        if ok ~= 0 then
            opt.errors = name .. " failed"
        end
        return ok == 0
    end)
target_end()
