add_moduledirs(path.join(os.scriptdir(), "modules"))
local component = get_config("component") or ""
local SELECTED = backports_selection and backports_selection() or os.getenv("REVENANT_BACKPORTS_LIBRARIES")
SELECTED = SELECTED ~= "" and SELECTED or nil
local BORROWS_LIBRARIES = {SwiftUI = true, SwiftUIDemo = true, Combine = true}
local selected_by_name = BORROWS_LIBRARIES[component] and SELECTED ~= nil
if component ~= "" and component ~= "Backports" and component ~= "Swift" and not selected_by_name then
    return
end

if component == "Swift" then
    includes("src/Swift", "src/SwiftUIOverlays")
    return
end

local ROOT = path.normalize(path.absolute(path.join(os.scriptdir(), "..", "..")))
local TOOLS = path.absolute(path.join(os.scriptdir(), "tools"))
local TESTS = path.absolute(path.join(os.scriptdir(), "tests"))
local SKELETON = path.join(ROOT, "build", "generated", "backports", "skeleton")
local SRC = path.absolute(path.join(os.scriptdir(), "src"))
local STD_UNEXPORTED = path.join(os.getenv("REVENANT_CACHE") or path.join(ROOT, "build"), "std_namespace.unexp")
local STD_UNEXPORTED_WRITTEN = false

includes("tools/library_list.lua")
includes("tools/subset.lua")
includes("tools/library_target.lua")
local LIBRARIES, UNKNOWN_LIBRARY = backports_subset(backports_libraries(), SELECTED)
if UNKNOWN_LIBRARY then
    backports_refuse(UNKNOWN_LIBRARY)
end

add_requires("toolchain@iphoneos-firmware 6.0+iPod4.1", {alias = "iphoneos-firmware-armv7-6.0", host = true})
add_requires("toolchain@iphoneos-firmware 6.1.3+iPhone4.1", {alias = "iphoneos-firmware-armv7-6.1.3", host = true})

if is_plat("iphoneos") then
    includes(path.join(ROOT, "packages", "apple_sdk.lua"))
    local packages, unknown_package = backports_requires(LIBRARIES)
    if unknown_package then
        backports_refuse(unknown_package)
    end
    for _, package in ipairs(packages) do
        add_requires(package.requirement, {alias = package.name, configs = package.configs})
    end
end

if is_plat("iphoneos") then
    local skeleton_generated = false

    local function open_gap(name, cause)
        before_build(function (target)
            local toolchain = target:toolchain("apple-ios")
            toolchain:load()
            raise("%s is not yet backported to iOS %s: %s; see the open gaps in frameworks/Backports/README.md", name,
                toolchain:config("deployment"), cause)
        end)
    end

    rule("backports.aliased")
        on_config(function (target)
            local aliases = import("host_alias", {rootdir = TOOLS, anonymous = true})
            target:add("ldflags", aliases.flags(target:sourcefiles()))
        end)
    rule_end()

    local CODING = path.join(SRC, "Intents", "coding")
    local WEBAUTH = path.join(SRC, "CloudKit", "webauth")
    local TWEAK = path.join(SRC, "CallKit", "tweak")

    local RELEASE = path.join(SRC, "Release")

    target("RevenantRelease")
        set_kind("static")
        add_rules("revenant::apple-ios")
        set_values("apple.lowered_objc", "false")
        set_optimize("smallest")
        add_cflags("-Os", "-fvisibility=hidden")
        add_files(path.join(RELEASE, "RevenantRelease.c"))
        add_headerfiles(path.join(RELEASE, "*.h"))
        add_includedirs(RELEASE, {public = true})
        before_build(function (target)
            local toolchain = target:toolchain("apple-ios")
            toolchain:load()
            local plist = path.join(toolchain:config("sdkdir"), "System", "Library", "CoreServices", "SystemVersion.plist")
            local build = os.iorunv("plutil", {"-extract", "ProductBuildVersion", "raw", "-o", "-", plist}):trim()
            target:add("defines", 'REVENANT_RELEASE="' .. toolchain:config("sdk") .. '"', 'REVENANT_RELEASE_BUILD="' .. build .. '"')
        end)

    target("RevenantCoding")
        set_kind("static")
        add_rules("revenant::apple-ios")
        set_optimize("smallest")
        add_cflags("-Os", "-fvisibility=hidden")
        add_mflags("-fobjc-arc")
        add_files(path.join(CODING, "*.m"))
        add_headerfiles(path.join(CODING, "*.h"))
        add_includedirs(CODING, {public = true})

    if backports_uses(LIBRARIES, "RevenantCKWebAuth") then
        target("RevenantCKWebAuth")
            set_kind("static")
            add_rules("revenant::apple-ios")
            set_optimize("smallest")
            add_cflags("-Os", "-fvisibility=hidden", "-fno-strict-aliasing")
            add_files(path.join(WEBAUTH, "RevenantCKWebAuth.c"))
            add_headerfiles(path.join(WEBAUTH, "RevenantCKWebAuth.h"))
            add_includedirs(WEBAUTH, {public = true})
            add_packages("micro-ecc", {public = true})
    end

    target("revenant-callkit-screen")
        set_default(false)
        add_rules("revenant::tweak")
        add_files(path.join(TWEAK, "RevenantCallScreenTweak.m"))
        add_frameworks("UIKit", "Foundation", "QuartzCore", "CoreGraphics")
        set_values("tweak.filter", path.join(TWEAK, "springboard.plist"))
        set_values("revenant.control", path.join(TWEAK, "control"))
        set_values("revenant.version", "1.0.0")

    local ALTICON = path.join(SRC, "UIKit", "tweak")

    target("revenant-alticon")
        set_default(false)
        add_rules("revenant::tweak")
        add_files(path.join(ALTICON, "RevenantAlternateIconTweak.m"))
        add_frameworks("UIKit", "Foundation", "QuartzCore", "CoreGraphics")
        set_values("tweak.filter", path.join(ALTICON, "springboard.plist"))
        set_values("revenant.control", path.join(ALTICON, "control"))
        set_values("revenant.version", "1.0.0")

    local INSTALLD = path.join(SRC, "Installd")

    target("revenant-installd")
        set_default(false)
        add_rules("revenant::tweak")
        add_files(path.join(INSTALLD, "tweak", "RevenantInstalldTweak.c"), path.join(INSTALLD, "RevenantInstalld.c"))
        add_includedirs(INSTALLD)
        add_deps("RevenantRelease")
        add_frameworks("CoreFoundation")
        set_values("tweak.filter", path.join(INSTALLD, "tweak", "installd.plist"))
        set_values("revenant.control", path.join(INSTALLD, "tweak", "control"))
        set_values("revenant.version", "1.0.0")

    for _, library in ipairs(LIBRARIES) do
        target(library.name)
            backports_library_target(library, {suffix = "Backports", package = "org.revenant.backports"})
            set_values("revenant.library", "shared")
            if library.gap then
                open_gap(table.unpack(library.gap))
            end
            on_load(function (target)
                target:add("shflags", table.unpack(import("revenant.apple.backports_versions", {anonymous = true}).flags()))
                target:add("shflags", "-Wl,-unexported_symbols_list," .. STD_UNEXPORTED, {force = true})
                local reexports = import("reexports", {rootdir = TOOLS, anonymous = true}).of(library)
                if #reexports.symbols > 0 then
                    local list = path.join(target:autogendir(), "reexported-" .. hash.strhash128(reexports.text) .. ".txt")
                    io.writefile(list, reexports.text)
                    target:add("shflags", "-Wl,-reexported_symbols_list," .. list, {force = true})
                    for _, framework in ipairs(reexports.frameworks) do
                        target:add("shflags", "-Wl,-weak_framework," .. framework, {force = true})
                    end
                end
            end)
            after_build(function (target)
                import("library_checks", {rootdir = TOOLS, anonymous = true}).backports(library, target:targetfile())
            end)
            on_config(function (target)
                if not STD_UNEXPORTED_WRITTEN then
                    io.writefile(STD_UNEXPORTED, "*St3__1*\n")
                    STD_UNEXPORTED_WRITTEN = true
                end
                if not skeleton_generated then
                    local started = os.mclock()
                    local toolchain = target:toolchain("apple-ios")
                    toolchain:load()
                    os.execv(os.programfile(), {"l", "-P", ROOT, path.join(TOOLS, "generate.lua")}, {envs = {REVENANT_GEN_SDK = toolchain:config("sdkdir")}})
                    print(string.format("timing: skeleton generation (generate.lua process): %.1f s", (os.mclock() - started) / 1000))
                    skeleton_generated = true
                end
                local files = {}
                for _, file in ipairs({path.join(SKELETON, library.folder .. ".m")}) do
                    if os.isfile(file) then
                        table.insert(files, file)
                    end
                end
                if #files > 0 then
                    table.insert(files, path.join(SKELETON, "registrar.m"))
                    target:add("files", table.unpack(files))
                end
                local weak = path.join(SKELETON, library.folder .. ".weak")
                if os.isfile(weak) then
                    for flag in io.readfile(weak):gmatch("[^\n]+") do
                        target:add("shflags", flag, {force = true})
                    end
                end
            end)
    end
end

if is_plat("iphoneos") and not SELECTED and component == "" then
    includes("gateway.lua")
end

if not is_plat("iphoneos") and is_arch("arm64", "x86_64") then
    add_requires("revenant@zxing-cpp v3.1.1", {alias = "zxing-cpp"})
    add_requires("revenant@tesseract 5.5.3", {alias = "tesseract"})
    add_requires("revenant@leptonica 1.85.0", {alias = "leptonica"})
    add_requires("revenant@tessdata", {alias = "tessdata", configs = {languages = "all"}})
end

local HOST_LIBRARIES = {"boringssl", "lzfse", "lz4", "xz", "box2d"}

if not is_plat("iphoneos") then
    add_requires("toolchain@iphoneos-sdk 26.2", {alias = "iphoneos-sdk", system = false})
    for _, name in ipairs(HOST_LIBRARIES) do
        add_requires(backports_requirement(name), {alias = name, system = false})
    end
end

local function backports_tests(name, scripts, deps)
    target(name)
        set_kind("phony")
        set_default(false)
        if not is_plat("iphoneos") then
            add_packages("iphoneos-sdk", table.unpack(HOST_LIBRARIES))
        end
        for _, dep in ipairs(deps or {}) do
            add_deps(dep, {inherit = false})
        end
        for suite in pairs(scripts) do
            add_tests(suite)
        end
        on_test(function (target, opt)
            local envs = {}
            for _, dep in ipairs(target:orderdeps()) do
                if dep:name() == "air2es" then
                    envs.REVENANT_AIR2ES = path.absolute(dep:targetfile())
                elseif dep:name() == "FoundationBackports" then
                    envs.REVENANT_BACKPORT_LIBRARIES = path.absolute(dep:targetdir())
                end
            end
            local sdk = target:pkg("iphoneos-sdk")
            if sdk then
                envs.REVENANT_GEN_SDK = os.dirs(path.join(import("revenant.apple.sdk", {anonymous = true}).developer(sdk:installdir()), "Platforms", "iPhoneOS.platform", "Developer", "SDKs", "iPhoneOS*.sdk"))[1]
            end
            for _, name in ipairs(HOST_LIBRARIES) do
                if target:pkg(name) then
                    envs["REVENANT_" .. name:upper()] = target:pkg(name):installdir()
                end
            end
            local ok = import("revenant.workspace", {anonymous = true}).task(target:name() .. "-" .. path.filename(opt.name), function ()
                return os.execv(os.programfile(), {"l", "-P", ROOT, path.join(TESTS, scripts[path.filename(opt.name)])}, {try = true, curdir = ROOT, envs = envs})
            end)
            if ok ~= 0 then
                opt.errors = path.filename(opt.name) .. " failed"
            end
            return ok == 0
        end)
    target_end()
end

backports_tests("vimage_scale", {vimage_scale = "vimage_scale_test.lua"})

if path.absolute(os.projectdir()) == ROOT and (get_config("component") or "") == "" then
    includes("tests/packaging")
end

if is_plat("iphoneos") and not SELECTED then
    local PROBE = path.join(os.scriptdir(), "tests", "device_probe")
    local PROBE_UIKIT = path.join(os.scriptdir(), "tests", "UIKit")
    local PROBE_FIXTURES = {path.join(os.scriptdir(), "tests", "UIKit", "asset_catalog", "Fixture.xcassets"),
                            path.join(os.scriptdir(), "tests", "UIKit", "asset_image", "Fixture.xcassets")}

    target("AssetCatalogProbe")
        set_kind("binary")
        set_default(false)
        add_rules("revenant::apple-ios")
        add_files(path.join(PROBE, "asset_catalog_probe_main.m"), path.join(SRC, "UIKit", "RevenantAssetCatalog.m"),
                  path.join(SRC, "UIKit", "RevenantAssetImage.m"), path.join(SRC, "UIKit", "RevenantAssetStream.m"),
                  path.join(SRC, "UIKit", "RevenantAssetDeepmap.m"), path.join(SRC, "UIKit", "RevenantAssetColor.m"),
                  path.join(SRC, "UIKit", "RevenantAssetLookup.m"), path.join(SRC, "UIKit", "UIImage+RevenantAssetCatalog.m"),
                  path.join(SRC, "UIKit", "UIColor+NamedAndDisplayP311.m"), path.join(SRC, "UIKit", "RevenantColorSpace.c"),
                  path.join(SRC, "Compression", "CompressionBuffer.c"))
        add_includedirs(PROBE, PROBE_UIKIT, path.join(SRC, "UIKit"), path.join(SRC, "Compression"))
        add_mflags("-fobjc-arc", "-Wno-deprecated-declarations")
        add_defines("REVENANT_GATEWAY")
        add_frameworks("Foundation", "UIKit", "CoreGraphics", "ImageIO")
        add_packages("lzfse", "lz4", "xz", "zlib")
        on_config(function (target)
            target:add("includedirs", target:autogendir())
        end)
        before_build(function (target)
            local developer = os.getenv("DEVELOPER_DIR")
            if not developer then
                raise("AssetCatalogProbe builds its catalogues with actool: set DEVELOPER_DIR to an Xcode developer folder")
            end
            local stage = path.join(target:autogendir(), "probe-stage")
            os.tryrm(stage)
            os.mkdir(path.join(stage, "src"))
            os.cp(PROBE_FIXTURES[1], path.join(stage, "src", "Catalog.xcassets"))
            os.cp(PROBE_FIXTURES[2], path.join(stage, "src", "Images.xcassets"))
            local envs = {DEVELOPER_DIR = developer}
            local function compile(out, minimum, folders)
                os.mkdir(out)
                local args = table.join(folders, {"--compile", out, "--platform", "iphoneos", "--minimum-deployment-target", minimum,
                                                   "--target-device", "iphone", "--output-partial-info-plist", path.join(out, "partial.plist")})
                os.vrunv(path.join(developer, "usr", "bin", "actool"), args, {envs = envs})
                return path.join(out, "Assets.car")
            end
            local car7 = compile(path.join(stage, "car7"), "7.0", {path.join(stage, "src", "Catalog.xcassets"), path.join(stage, "src", "Images.xcassets")})
            local car9 = compile(path.join(stage, "car9"), "9.0", {path.join(stage, "src", "Images.xcassets")})
            os.cp(car7, path.join(stage, "Assets.car"))
            os.cp(path.join(stage, "car7", "*.jpg"), stage)
            os.cp(car9, path.join(stage, "Assets9.car"))
            local generator = path.join(stage, "asset_catalog_expected")
            os.vrunv("xcrun", {"--sdk", "macosx", "clang", "-fobjc-arc", "-Wno-deprecated-declarations",
                     "-I" .. PROBE, "-I" .. PROBE_UIKIT, path.join(PROBE, "asset_catalog_expected_main.m"),
                     "-framework", "Foundation", "-framework", "CoreGraphics", "-o", generator}, {envs = envs})
            local header = path.join(target:autogendir(), "asset_catalog_expected.h")
            os.vrunv(generator, {stage, header})
        end)
        after_build(function (target)
            local bundle = path.join(target:targetdir(), "AssetCatalogProbe-bundle")
            os.tryrm(bundle)
            os.mkdir(bundle)
            os.cp(target:targetfile(), path.join(bundle, "AssetCatalogProbe"))
            os.cp(path.join(PROBE, "Info.plist"), path.join(bundle, "Info.plist"))
            local stage = path.join(target:autogendir(), "probe-stage")
            os.cp(path.join(stage, "Assets.car"), path.join(bundle, "Assets.car"))
            os.cp(path.join(stage, "Assets9.car"), path.join(bundle, "Assets9.car"))
            os.cp(path.join(stage, "*.jpg"), bundle)
        end)
    target_end()
end

if is_plat("iphoneos") and not SELECTED then
    target("MarkdownDumpProbe")
        set_kind("binary")
        set_default(false)
        add_rules("revenant::daemon")
        add_files("tests/device_probe/markdown_dump_main.m", "src/Foundation/NSAttributedStringMarkdown15.m", "src/Foundation/RevenantMarkdownParser.m", "src/Foundation/RevenantMarkdownEntities.m",
                  "src/Foundation/NSAttributedStringMarkdownSourcePosition.m", "src/Foundation/NSPresentationIntent15.m", "src/Foundation/NSURL+Encoding17.m",
                  "src/Foundation/NSURLComponents+Encoding17.m", "src/Foundation/NSURLComponents.m", "src/Foundation/RevenantURLGrammar.m", "src/Foundation/RevenantURLParser.m",
                  "src/Foundation/RevenantURLReference.m", "src/Foundation/NSCharacterSet+URLUtilities.m", "src/Foundation/NSString+URLUtilities.m", "src/Foundation/NSURLComponents+String.m")
        add_mflags("-fobjc-arc", "-Wno-unguarded-availability-new", "-Wno-unguarded-availability")
        add_frameworks("Foundation", "UIKit", "CoreGraphics")
        add_syslinks("objc")
    target_end()

    target("TrackFrameDurationTest")
        set_kind("binary")
        set_default(false)
        add_rules("revenant::daemon")
        add_files("tests/AVFoundation/track_frame_duration_test.m", "src/AVFoundation/AVAssetTrackFrameDuration7.m")
        add_includedirs("tests/Foundation")
        add_mflags("-fobjc-arc", "-Wno-unguarded-availability-new", "-Wno-unguarded-availability")
        add_frameworks("Foundation", "AVFoundation", "CoreMedia", "CoreVideo")
        add_syslinks("objc")
    target_end()

    target("SpriteKitActionsBenchmark")
        add_rules("revenant::app")
        set_default(false)
        add_deps("SpriteKitBackports")
        add_files("tests/SpriteKit/actions_benchmark.m")
        add_frameworks("Foundation", "UIKit", "QuartzCore", "CoreGraphics")
        add_mflags("-fobjc-arc")
        set_values("app.plist-file", "tests/SpriteKit/actions-benchmark-Info.plist")
    target_end()

    target("SpriteKitSpriteBenchmark")
        add_rules("revenant::app")
        set_default(false)
        add_deps("SpriteKitBackports")
        add_files("tests/SpriteKit/sprite_benchmark.m")
        add_frameworks("Foundation", "UIKit", "QuartzCore", "CoreGraphics")
        add_mflags("-fobjc-arc")
        set_values("app.plist-file", "tests/SpriteKit/sprite-benchmark-Info.plist")
    target_end()

    target("SpriteKitCropPhone")
        set_kind("binary")
        set_default(false)
        set_group("device")
        add_rules("revenant::apple-ios")
        add_files("tests/SpriteKit/crop_phone_main.m")
        add_files("src/SpriteKit/SKAction8.m")
        add_files("src/SpriteKit/SKActionEngine8.m")
        add_files("src/SpriteKit/SKCamera8.m")
        add_files("src/SpriteKit/SKConstraint8.m")
        add_files("src/SpriteKit/SKGL8.m")
        add_files("src/SpriteKit/SKKeyframeSequence8.m")
        add_files("src/SpriteKit/SKNodeTransform8.m")
        add_files("src/SpriteKit/SKRange8.m")
        add_files("src/SpriteKit/SKRaster8.m")
        add_files("src/SpriteKit/SKReachConstraints8.m")
        add_files("src/SpriteKit/SKRegion8.m")
        add_files("src/SpriteKit/SKRender8.m")
        add_files("src/SpriteKit/SpriteKit7.m")
        add_files("src/SpriteKit/SpriteKit8.m")
        add_files("src/SpriteKit/SpriteKit9.m")
        add_files("src/SpriteKit/SpriteKitCamera7.m")
        add_files("src/SpriteKit/SpriteKitCrop7.m")
        add_files("src/SpriteKit/SpriteKitEffect7.m")
        add_files("src/SpriteKit/SpriteKitLabel7.m")
        add_files("src/SpriteKit/SpriteKitScene7.m")
        add_files("src/SpriteKit/SpriteKitScene8.m")
        add_files("src/SpriteKit/SpriteKitShape7.m")
        add_files("src/SpriteKit/SpriteKitSprite7.m")
        add_files("src/SpriteKit/SKTextureAtlas8.m")
        add_files("src/SpriteKit/SpriteKitTexture7.m")
        add_files("src/SpriteKit/SpriteKitView7.m")
        add_mflags("-fobjc-arc")
        add_includedirs("src/SpriteKit")
        add_frameworks("Foundation", "UIKit", "QuartzCore", "CoreGraphics", "CoreText", "OpenGLES")
        add_ldflags("-Wl,-undefined,dynamic_lookup", {force = true})
    target_end()

    target("SpriteKitPhysicsBenchmark")
        add_rules("revenant::app")
        set_default(false)
        add_deps("SpriteKitBackports")
        add_files("tests/SpriteKit/physics_benchmark.m")
        add_frameworks("Foundation", "UIKit", "QuartzCore", "CoreGraphics")
        add_mflags("-fobjc-arc")
        set_values("app.plist-file", "tests/SpriteKit/physics-benchmark-Info.plist")
    target_end()

    target("AVFoundationCompositingBenchmark")
        add_rules("revenant::app")
        set_default(false)
        add_deps("AVFoundationBackports")
        add_files("tests/AVFoundation/compositing_benchmark.m")
        add_frameworks("Foundation", "AVFoundation", "CoreMedia", "CoreVideo", "CoreGraphics")
        add_mflags("-fobjc-arc")
        set_values("app.plist-file", "tests/AVFoundation/compositing-benchmark-Info.plist")
    target_end()

    target("SpriteKitConstraintsDisplayLink")
        add_rules("revenant::app")
        set_default(false)
        add_deps("SpriteKitBackports")
        add_files("tests/SpriteKit/constraints_displaylink.m")
        add_frameworks("Foundation", "UIKit", "QuartzCore", "CoreGraphics")
        add_mflags("-fobjc-arc")
        set_values("app.plist-file", "tests/SpriteKit/constraints-displaylink-Info.plist")
    target_end()

    backports_tests("backports_uikit", {uikit = "uikit_test.lua"})
    backports_tests("backports_avfoundation", {avfoundation = "avfoundation_test.lua"})
    backports_tests("backports_aliases", {alias_metaclass = "alias_metaclass_arm64_test.lua"})
    local built = {}
    for _, library in ipairs(LIBRARIES) do
        table.insert(built, library.name)
    end
    backports_tests("backports_libraries", {alias_adoption = "alias_adoption_test.lua", device_reads = "device_reads_test.lua", method_stubs = "method_stubs_test.lua"}, built)
else
    backports_tests("backports", {
        archived_settings = "archived_settings_test.lua",
        library_links = "library_links_test.lua",
        alias_protocols = "alias_protocols_test.lua",
        assetimage = "asset_image_backport_test.lua",
        ast_names = "ast_names_test.lua",
        attachment = "attachment_bounds_test.lua",
        audiotoolbox_event_listeners = "audiotoolbox_event_listeners_test.lua",
        audiotoolbox_listeners = "audiotoolbox_listeners_test.lua",
        audiotoolbox_listeners_interval = "audiotoolbox_listeners_interval_test.lua",
        audiotoolbox_listeners_race = "audiotoolbox_listeners_race_test.lua",
        avfoundation_compositing_export = "avfoundation_compositing_export_test.lua",
        avfoundation_compositing_export_defects = "avfoundation_compositing_export_defects_test.lua",
        avfoundation_automatic_selection = "avfoundation_automatic_selection_test.lua",
        avfoundation_content_information = "avfoundation_content_information_test.lua",
        avfoundation_legible_output = "avfoundation_legible_output_test.lua",
        avfoundation_legible_tracks = "avfoundation_legible_tracks_test.lua",
        avfoundation_playback_compositor = "avfoundation_playback_compositor_test.lua",
        avfoundation_legible_timing = "avfoundation_legible_timing_test.lua",
        avfoundation_legible_read = "avfoundation_legible_read_test.lua",
        baseline_offset = "baseline_offset_oracle_test.lua",
        clock = "clock_uptime_test.lua",
        compression = "compression_roundtrip_test.lua",
        constant_values = "constant_values_test.lua",
        constants = "constants_test.lua",
        coretelephony = "coretelephony_test.lua",
        cloudkit_record = "cloudkit_record_oracle_test.lua",
        cloudkit_request_bodies = "cloudkit_request_bodies_test.lua",
        cloudkit_credentials = "cloudkit_credentials_test.lua",
        cloudkit_transport = "cloudkit_transport_test.lua",
        cloudkit_assets = "cloudkit_assets_test.lua",
        cryptotokenkit_tlv_atr = "cryptotokenkit_tlv_atr_test.lua",
        data_classes = "data_classes_test.lua",
        facts_folder = "facts_folder_test.lua",
        forwarders = "forwarders_test.lua",
        gameplaykit_agent = "gameplaykit_agent_test.lua",
        gameplaykit_components = "gameplaykit_components_test.lua",
        gameplaykit_goals = "gameplaykit_goals_test.lua",
        gameplaykit_noise = "gameplaykit_noise_test.lua",
        gameplaykit_strategist = "gameplaykit_strategist_test.lua",
        gameplaykit_tree = "gameplaykit_tree_test.lua",
        gameplaykit_tree_numeric = "gameplaykit_tree_numeric_test.lua",
        gameplaykit_minmax = "gameplaykit_minmax_test.lua",
        modelio_camera = "modelio_camera_test.lua",
        modelio_light = "modelio_light_test.lua",
        global_handles = "global_handles_test.lua",
        foundation_base64 = "foundation_base64_test.lua",
        foundation_url_resource_values = "foundation_url_resource_values_test.lua",
        imagecapture_constants = "imagecapture_constants_test.lua",
        imageio_destination = "imageio_destination_test.lua",
        imageio_metadata = "imageio_metadata_test.lua",
        imageio_source = "imageio_source_test.lua",
        iosurface = "iosurface_test.lua",
        library_selection = "library_selection_test.lua",
        libsystem = "libsystem_test.lua",
        libsystem_at = "libsystem_at_test.lua",
        libsystem_dispatch = "libsystem_dispatch_test.lua",
        libsystem_simd = "libsystem_simd_test.lua",
        libsystem_unfair = "libsystem_unfair_test.lua",
        lowered_import = "lowered_import_test.lua",
        lowering = "lowering_test.lua",
        markdownparser = "markdown_parser_oracle_test.lua",
        mediaaccessibility_captions = "mediaaccessibility_captions_test.lua",
        mediatoolbox_names = "mediatoolbox_names_test.lua",
        missing_report = "missing_report_test.lua",
        multipeer_api = "multipeerconnectivity_api_test.lua",
        multipeer_session = "multipeerconnectivity_session_test.lua",
        multipeer_peer = "multipeerconnectivity_peer_test.lua",
        multipeer_protocol = "multipeerconnectivity_protocol_test.lua",
        naturallanguage = "nl_test.lua",
        naturallanguageoverlay = "natural_language_overlay_test.lua",
        nested_project = "nested_project_test.lua",
        network = "network_test.lua",
        networkconnection = "network_connection_test.lua",
        networkextension_ondemand = "networkextension_ondemand_test.lua",
        networkextension_vpn = "networkextension_vpn_test.lua",
        networkpath = "network_path_test.lua",
        networktls = "network_tls_test.lua",
        networktlslistener = "network_tls_listener_test.lua",
        os_unfair_lock_header = "os_unfair_lock_header_test.lua",
        owned_results = "owned_results_test.lua",
        photos_adjustment = "photos_adjustment_test.lua",
        photos_content_editing_output = "photos_content_editing_output_test.lua",
        photos_picker_citations = "photos_picker_citations_test.lua",
        quartzcore_constants = "quartzcore_constants_test.lua",
        realityfoundation = "realityfoundation_oracle_test.lua",
        sec_access_control = "security_access_control_test.lua",
        sec_shared_web = "security_shared_web_test.lua",
        secure_collections = "secure_collections_test.lua",
        securetransport = "security_ssl_test.lua",
        setup_phases = "setup_phase_test.lua",
        sincospi_header = "sincospi_header_test.lua",
        spritekit_camera = "spritekit_camera_test.lua",
        spritekit_actions = "spritekit_actions_test.lua",
        spritekit_actions_more = "spritekit_actions_more_test.lua",
        spritekit_actions_variants = "spritekit_actions_variants_test.lua",
        spritekit_constraints = "spritekit_constraints_test.lua",
        spritekit_physics = "spritekit_physics_test.lua",
        spritekit_keyframes = "spritekit_keyframes_test.lua",
        spritekit_render = "spritekit_render_test.lua",
        spritekit_crop_asan = "spritekit_crop_asan_test.lua",
        spritekit_atlas = "spritekit_atlas_test.lua",
        spritekit_atlas_scale = "spritekit_atlas_scale_test.lua",
        spritekit_atlas_2x = "spritekit_atlas_2x_test.lua",
        spritekit_values = "spritekit_values_test.lua",
        storekit = "storekit_test.lua",
        translationbehaviour = "translation_behaviour_test.lua",
        typing_oracle = "uitextview_typing_oracle_test.lua",
        usernotifications = "user_notifications_test.lua",
        uti = "uti_test.lua",
        video_subscriber_account = "video_subscriber_account_test.lua",
        webkitdownload = "webkit_download_test.lua",
        webkitmessage = "webkit_script_message_test.lua",
        webkitvalues = "webkit_values_test.lua",
        webkitwindow = "webkit_window_test.lua"
    })
end

-- air2es needs toolchain@llvm with its libraries, so its check is declared where `--air2es=y` builds it.
if not is_plat("iphoneos") and has_config("air2es") then
    backports_tests("backports_air2es", {air2es = "air2es_test.lua"}, {"air2es"})
end

if path.absolute(os.projectdir()) == ROOT then
    emulate_cases("backports", path.join(os.scriptdir(), "tests", "emulate"), {"baseline", "tlsprobe", "networktls", "swiftmodules", "swiftdata"})
end

option("backports_libs", {type = "string", default = "", showmenu = true,
    description = "A folder of the Backports libraries (lib*Backports.dylib) that the runtime test app links and installs, for example the unpacked backports-libraries artifact of CI; empty uses the libraries this build makes."})

local RUNTIME = path.absolute(path.join(os.scriptdir(), "tests", "runtime"))
local RUNTIME_LIBS = get_config("backports_libs")
local RUNTIME_DIRECT = {
    "AVFAudioBackports",
    "AudioToolboxBackports",
    "MediaAccessibilityBackports",
    "MediaToolboxBackports",
    "IntentsBackports",
    "AVFoundationBackports",
    "CloudKitBackports",
    "ContactsBackports",
    "ContactsUIBackports",
    "CoreAudioKitBackports",
    "CoreDataBackports",
    "CoreMLBackports",
    "CoreMediaBackports",
    "CoreTextBackports",
    "CryptoTokenKitBackports",
    "FoundationBackports",
    "GameplayKitBackports",
    "ModelIOBackports",
    "HealthKitBackports",
    "IOSurfaceBackports",
    "ImageCaptureCoreBackports",
    "MetalBackports",
    "MultipeerConnectivityBackports",
    "OpenGLESBackports",
    "PassKitBackports",
    "PhotosBackports",
    "SceneKitBackports",
    "SpriteKitBackports",
    "SecurityBackports",
    "SocialBackports",
    "SystemBackports",
    "UIKitBackports",
    "UserNotificationsBackports",
    "VideoSubscriberAccountBackports",
    "VideoToolboxBackports",
    "WatchConnectivityBackports"
}
local RUNTIME_LINKS = table.join(RUNTIME_DIRECT, {"CoreFoundationBackports", "CoreGraphicsBackports", "GraphicsBackports"})

if is_plat("iphoneos") and get_config("tests") == "device" and not SELECTED then
    add_requires("revenant@emulator-guest", {alias = "emulator-guest"})
    add_requires("toolchain@emulator", {alias = "emulator"})
    add_requires("revenant@swiftshader", {alias = "swiftshader"})

    target("backports_runtime_app")
        set_kind("binary")
        set_default(false)
        add_rules("revenant::apple-ios")
        on_load(function (target)
            target:add("defines", 'REVENANT_BACKPORTS_LIB="' .. import("revenant.apple.device_layout", {anonymous = true}).lib("org.revenant.backports") .. '"')
        end)
        add_files(path.join(RUNTIME, "app", "*.m"), path.join(RUNTIME, "cases", "*.m"), path.join(RUNTIME, "measure", "*.m"))
        add_includedirs(path.join(RUNTIME, "app"))
        add_deps("RevenantInterposeProbe")
        add_mflags("-fobjc-arc")
        if RUNTIME_LIBS and RUNTIME_LIBS ~= "" then
            add_linkdirs(RUNTIME_LIBS)
            add_links(table.unpack(RUNTIME_LINKS))
        else
            add_deps("RevenantSystemProbe", table.unpack(RUNTIME_DIRECT))
        end
        add_frameworks("Foundation", "UIKit", "CoreGraphics", "CoreText", "QuartzCore", "OpenGLES", "OpenAL", "AudioToolbox", "AssetsLibrary", "Security", "AVFoundation", "CoreMedia", "CoreVideo", "VideoToolbox", "ImageIO", "AddressBook", "AddressBookUI", "CoreData", "CoreLocation", "PassKit")
        add_syslinks("objc", "sqlite3")
    target_end()

    target("RevenantWeakProbe")
        set_kind("shared")
        set_default(false)
        add_rules("revenant::apple-ios")
        add_files(path.join(RUNTIME, "probe", "weak_probe.c"))
        add_frameworks("Foundation")
    target_end()

    target("RevenantInterposeProbe")
        set_kind("shared")
        set_default(false)
        add_rules("revenant::apple-ios")
        add_files(path.join(RUNTIME, "probe", "interpose_probe.c"))
        on_load(function (target)
            target:add("shflags", "-Wl,-install_name," .. import("revenant.apple.device_layout", {anonymous = true}).lib("org.revenant.backports") .. "/libRevenantInterposeProbe.dylib", {force = true})
        end)
    target_end()

    target("RevenantMissingProbe")
        set_kind("shared")
        set_default(false)
        add_rules("revenant::apple-ios")
        add_files(path.join(RUNTIME, "probe", "missing_probe.c"))
        add_frameworks("Foundation")
        add_shflags("-Wl,-U,_OBJC_CLASS_$_RevenantNoSuchClass", {force = true})
    target_end()

    target("RevenantSystemProbe")
        set_kind("shared")
        set_default(false)
        add_rules("revenant::apple-ios")
        add_files(path.join(RUNTIME, "probe", "system_stand_in.m"))
        add_frameworks("Foundation")
        on_load(function (target)
            target:add("shflags", "-install_name", import("revenant.apple.device_layout", {anonymous = true}).lib("org.revenant.backports") .. "/libRevenantSystemProbe.dylib", {force = true})
        end)
    target_end()

    target("RevenantStaleAVFoundationProbe")
        set_kind("shared")
        set_default(false)
        add_rules("revenant::apple-ios")
        add_files(path.join(RUNTIME, "probe", "stale_avfoundation.m"))
        add_frameworks("Foundation")
        on_load(function (target)
            target:add("shflags", "-install_name", import("revenant.apple.device_layout", {anonymous = true}).lib("org.revenant.backports") .. "/libAVFoundationBackports.dylib", {force = true})
        end)
    target_end()

    target("RevenantStaleUserProbe")
        set_kind("shared")
        set_default(false)
        add_rules("revenant::apple-ios")
        add_files(path.join(RUNTIME, "probe", "stale_user.m"))
        add_deps("RevenantStaleAVFoundationProbe")
        add_frameworks("Foundation")
        on_load(function (target)
            target:add("shflags", "-install_name", import("revenant.apple.device_layout", {anonymous = true}).lib("org.revenant.backports") .. "/libRevenantStaleUserProbe.dylib", {force = true})
        end)
    target_end()

    target("backports_runtime")
        set_kind("phony")
        set_default(false)
        set_group("device")
        add_deps("backports_runtime_app", "RevenantWeakProbe", "RevenantMissingProbe", "RevenantSystemProbe", "RevenantStaleUserProbe")
        add_packages("emulator-guest", "emulator", "swiftshader")
        add_tests("hooks_installed")
        add_tests("automatic_selection")
        add_tests("legible_read")
        add_tests("playback_compositor")
        add_tests("foundation_url_components")
        add_tests("foundation_url_resource_values")
        add_tests("foundation_url_local_keys")
        add_tests("accessibility_custom_actions")
        add_tests("foundation_file_handle")
        add_tests("loader_class_backport")
        add_tests("flat_class_launch")
        add_tests("screenshot_notification")
        add_tests("directory_attributes")
        add_tests("photos_assets")
        add_tests("multipeer_session")
        add_tests("multipeer_ui")
        add_tests("weak_class_binding")
        add_tests("missing_class_binding")
        add_tests("keybag_lock_state")
        add_tests("iosurface_surface")
        add_tests("gameplaykit_classes")
        add_tests("modelio_classes")
        add_tests("interpose_launch", {should_fail = true})
        add_tests("scenekit_render")
        add_tests("scenekit_members")
        add_tests("spritekit_batches")
        add_tests("spritekit_placeholder")
        add_tests("spritekit_view")
        add_tests("spritekit_textures")
        add_tests("spritekit_labels")
        add_tests("spritekit_camera")
        add_tests("spritekit_crop")
        add_tests("spritekit_atlas")
        add_tests("spritekit_atlas_more")
        add_tests("spritekit_atlas_2x")
        add_tests("spritekit_atlas_preload")
        add_tests("alias_public_name")
        add_tests("alias_system_class")
        add_tests("written_methods")
        add_tests("libsystem_simd")
        add_tests("cf_mutable_cast")
        add_tests("cf_validated_format")
        add_tests("colour_conversion")
        add_tests("gesture_failure")
        add_tests("popover_controller_background_color")
        add_tests("uitextfield_alignment")
        add_tests("uitextview_typing_attributes")
        add_tests("coretext_fallback_cascade")
        add_tests("coregraphics_image_type")
        add_tests("metal_buffer_texture")
        add_tests("metal_narrow_textures")
        add_tests("metal_shared_event_device")
        add_tests("backport_impl_video_toolbox")
        add_tests("backport_impl_video_toolbox_h264")
        add_tests("coretext_baseline_offset")
        add_tests("backport_impl_shadowed")
        add_tests("avfoundation_display_layer")
        add_tests("avfoundation_audio_converter")
        add_tests("avfoundation_system_display_layer")
        add_tests("avfoundation_class_reexport")
        add_tests("avfoundation_timebase_probe")
        add_tests("avfoundation_display_layer_formats")
        add_tests("avfoundation_synchronizer_observers")
        add_tests("avfoundation_audio_session_hint")
        add_tests("avfoundation_audio_session_options")
        add_tests("avfoundation_capture_format")
        add_tests("caspring_animation_cast")
        add_tests("caspring_animation_coding")
        add_tests("protocol_uimutabletraits")
        add_tests("trait_style_default")
        add_tests("imageio_metadata")
        add_tests("video_subscriber_account")
        add_tests("watch_connectivity")
        add_tests("imagecapture_constants")
        add_tests("cryptotokenkit_tlv_atr")
        add_tests("audiotoolbox_listeners")
        add_tests("audiotoolbox_event_listeners")
        add_tests("mediaaccessibility_captions")
        add_tests("mediatoolbox_names")
        add_tests("addressbook_composite")
        add_tests("intents_value_classes")
        add_tests("protocol_ck_key_value_setting")
        add_tests("cloudkit_record_value")
        add_tests("cloudkit_record")
        add_tests("cloudkit_no_account")
        add_tests("cloudkit_token_archive")
        add_tests("cloudkit_operations")
        add_tests("cloudkit_assets")
        add_tests("secure_collections")
        add_tests("coredata_model_cache")
        add_tests("contacts_ui")
        add_tests("social_compose")
        add_tests("photos_live_photo_view")
        add_tests("healthkit_activity_ring")
        add_tests("coreaudiokit_screens")
        add_tests("user_defaults_saving")
        add_tests("passkit_wallet")
        add_tests("user_notifications_delivered")
        add_tests("passkit_chain_hierarchy")
        on_test(function (target, opt)
            local case = path.filename(opt.name)
            local failures = import("driver", {rootdir = RUNTIME, anonymous = true}).failures(case, target)
            for _, failure in ipairs(failures) do
                cprint("${red}%s: %s", case, failure)
            end
            if opt.should_fail then
                return #failures > 0 and failures[1]:find("^the check must pass", 1) ~= nil
            end
            return #failures == 0
        end)
    target_end()
end

if is_plat("iphoneos") and not SELECTED then
    target("SecurityKeyDataProbe")
        set_kind("binary")
        set_default(false)
        add_rules("revenant::apple-ios", "backports.aliased")
        add_deps("RevenantCKWebAuth")
        before_build(function (target)
            local fixtures = path.join(target:autogendir(), "keydata")
            os.mkdir(fixtures)
            import("Security.keydata.generate", {rootdir = TESTS, anonymous = true}).write(fixtures)
            target:add("includedirs", fixtures)
        end)
        add_files(path.join(TESTS, "Security", "keydata", "main.c"),
                  path.join(SRC, "Security", "SecurityFunctions10_0_1.m"), path.join(SRC, "Security", "SecKey100.m"),
                  path.join(SRC, "Security", "SecKeyElliptic10.m"), path.join(SRC, "Security", "SecureEnclaveKey9.m"),
                  path.join(SRC, "Security", "RevenantSecKeyFail.m"), path.join(SRC, "Security", "SecItemAccessControl8.m"),
                  path.join(SRC, "Security", "SecAccessControl8.m"), path.join(SRC, "Security", "SecurityNames100.m"),
                  path.join(SRC, "Security", "SecurityNames90.m"), path.join(SRC, "Security", "SecUseAuthentication9.m"),
                  path.join(SRC, "LocalAuthentication", "LAContext.m"), path.join(SRC, "LocalAuthentication", "LAErrorDomain.m"),
                  path.join(SRC, "LocalAuthentication", "RevenantPasscode.m"), path.join(SRC, "LocalAuthentication", "RevenantPasscodeKeyBag.m"))
        add_cflags("-Wno-deprecated-declarations")
        add_mflags("-fobjc-arc", "-Wno-unguarded-availability-new", "-Wno-unguarded-availability")
        add_ldflags("-Wl,-undefined,dynamic_lookup", {force = true})
        add_frameworks("Foundation", "Security", "CoreFoundation", "UIKit")
    target_end()

end

option("air2cpu", {default = false, showmenu = true,
    description = "Build air2cpu, the host tool that turns the AIR of a Metal compute kernel into the C kernel table the Metal port reads. It reads LLVM IR, so it needs toolchain@llvm with its libraries; the configure is not for iphoneos."})

option("air2es", {default = false, showmenu = true,
    description = "Build air2es, the host tool that turns the AIR of a Metal render library into the OpenGL ES 2 folder (`<metallib>.es2/`) the Metal port loads. It reads LLVM IR, so it needs toolchain@llvm with its libraries; the configure is not for iphoneos."})

option("metal_toolchain", {default = false, showmenu = true,
    description = "Install toolchain@metal-toolchain, Apple's metal and metallib, which tools/metal_sampler_table.lua and tools/metal_corpus.lua run. REVENANT_METAL_TOOLCHAIN_DMG must name the exported MetalToolchain .dmg; the configure is not for iphoneos."})

option("shader_harness", {default = false, showmenu = true,
    description = "Build metal_shader_harness, which runs each shader of a metallib on the Mac's own Metal and its air2es GLSL on ANGLE, then compares the pixels. REVENANT_ANGLE_CEF must name the Libraries folder of the official Chromium Embedded Framework 144.0.15.0 minimal macOS arm64 bundle; its four ANGLE files are checked against ANGLE_PINS before the build copies them; the configure is not for iphoneos."})

local ANGLE_PINS = {
    ["libEGL.dylib"] = "138c6b53ea9e1d9dc905caa1c6502cc22609bb28deb4be59cdb11c73b3a85c01",
    ["libGLESv2.dylib"] = "e70c5051d8b979da4e0ed88290cce03cf4e3ebf145cc8ee46cd4661ab7bfe2f9",
    ["libvk_swiftshader.dylib"] = "08a162491191cd6acaf16e85372a2f02c86dda8fe06977cbda1d458d968c5386",
    ["vk_swiftshader_icd.json"] = "d717d915e31e7c27948b80b36ab34e2d897888114c5c7d0af835f93eb53e58f5",
}

if not is_plat("iphoneos") and (has_config("air2cpu") or has_config("air2es")) then
    add_requires("toolchain@llvm 21.1.6", {alias = "llvm"})
end

if not is_plat("iphoneos") and has_config("air2cpu") then
    target("air2cpu")
        set_kind("binary")
        set_default(false)
        add_files(path.join(SRC, "air2cpu", "air2cpu.cpp"))
        add_packages("llvm")
    target_end()
end

if not is_plat("iphoneos") and has_config("metal_toolchain") then
    add_requires("toolchain@metal-toolchain", {alias = "metal-toolchain", system = false})
end

if not is_plat("iphoneos") and has_config("air2es") then
    includes("src/air2es")
end

if not is_plat("iphoneos") and has_config("shader_harness") then
    target("metal_shader_harness")
        set_kind("binary")
        set_default(false)
        add_files(path.join(os.scriptdir(), "tools", "shader_harness", "main.m"))
        add_mflags("-fobjc-arc", "-Wno-deprecated-declarations")
        add_frameworks("Foundation", "Metal")
        before_build(function (target)
            local source = os.getenv("REVENANT_ANGLE_CEF")
            assert(source and os.isdir(source), "metal_shader_harness needs REVENANT_ANGLE_CEF=<the Libraries folder of the official Chromium Embedded Framework 144.0.15.0 minimal macOS arm64 bundle>")
            local lib = path.join(target:targetdir(), "angle")
            if not os.isdir(lib) then
                os.mkdir(lib)
            end
            for name, digest in pairs(ANGLE_PINS) do
                local file = path.join(source, name)
                assert(os.isfile(file), "the CEF bundle has no " .. name)
                assert(hash.sha256(file) == digest, name .. " is not the pinned file: its sha256 differs")
                os.cp(file, path.join(lib, name))
            end
        end)
        on_config(function (target)
            target:add("defines", 'REVENANT_ANGLE_LIB="' .. path.absolute(path.join(target:targetdir(), "angle")) .. '"')
        end)
    target_end()
end

local FOUNDATION_TESTS = {
    expression = {"NSExpression+AllowEvaluation7.m"},
    date_components = {"NSDateComponents+Component8.m"},
    validated_format = {"NSString+ValidatedFormat.m"},
    file_relationship = {"NSFileManager+Relationship8.m"},
    underlying_errors = {"NSError+UnderlyingErrors14.m"},
    expression_members = {"NSExpression+AnyKey7.m", "NSExpression+ConditionalMembers9.m", "NSExpression+Conditional.m"},
    calendar_next_date = {"NSCalendar+NextDate8.m", "NSCalendar+Components.m", "NSDateComponents+Component8.m", "RevenantCalendarUnits.m"},
    calendar_match = {"NSCalendar+NextDate8.m", "NSCalendar+Components.m", "NSDateComponents+Component8.m", "RevenantCalendarUnits.m"},
    calendar_day_changed = {"NSCalendarDayChanged8.m"},
    coder_minimum_length = {"NSCoder+MinimumLength184.m"},
    bundle_localizations = {"NSBundle+Localizations184.m"},
    date_components_day = {"NSDateComponents+DayOfYear18.m", "NSDateComponents+RepeatedDay26.m", "NSDateComponents+Component8.m", "NSCalendar+Components.m", "RevenantCalendarUnits.m"},
    shared_observers = {"NSKeyValueSharedObservers18.m"},
    progress_publish = {"NSProgress+Publish7.m"},
    measurement_formatter = {"NSMeasurementFormatter.m", "RevenantMeasurementData.m", "RevenantUnitFormat.m"},
    attributed_format_context = {"NSAttributedStringLocalizedFormat15.m", "NSAttributedStringKeys15.m"},
    url_cache_since = {"NSURLCache+Since8.m"},
    formatting_context = {"NSFormattingContext8.m"},
    file_items = {"NSFileManager+Trash11.m", "NSURL+AliasFile8.m", "NSFileVersion+Properties8.m", "NSString+VariantWidth9.m"},
    header_bytes = {"RevenantHeaderBytes.m"},
}

local QUARTZCORE_TESTS = {
    protocols = {"QuartzCoreProtocols10.m"},
    spring_animation = {"RevenantSpringSolver.m", "RevenantSpringKeyframes.m", "CASpringAnimation.m"},
    contents_multiply_color = {"CALayer+ContentsMultiplyColor.m"},
}

local CORETEXT_TESTS = {
    font_descriptors = {"RevenantFontDescriptors.m"},
}

local SCENEKIT_TESTS = {
    action_math = {"RevenantSCNActionMath.m"},
    clock = {"RevenantSCNClock.m"},
    jitter = {"RevenantSCNJitter.m"},
    picking = {"RevenantSCNGeometry.m"},
    action_run = {"SCNAction.m", "RevenantSCNActionRun.m", "RevenantSCNActionMath.m"},
}


local function host_tests(folder, tests, library, frameworks, options)
    options = options or {}
    local TESTS = path.join(os.scriptdir(), "tests", folder)
    for name, sources in pairs(tests) do
        target(folder .. "Backports_" .. name .. "_test")
            set_kind("binary")
            set_plat("macosx")
            set_arch("arm64")
            set_default(false)
            add_files(path.join(TESTS, name .. "_test." .. (options.extension or "m")))
            for _, source in ipairs(options.test_sources or {}) do
                add_files(path.join(TESTS, source))
            end
            for _, source in ipairs(sources) do
                local defines = options.file_defines and options.file_defines[source]
                add_files(path.join(SRC, library or folder, source), defines and {defines = defines} or nil)
            end
            add_includedirs(TESTS, path.join(os.scriptdir(), "tests", "Foundation"), path.join(SRC, "Foundation"), path.join(SRC, library or folder))
            add_mflags("-fobjc-arc")
            add_mxxflags("-fobjc-arc")
            add_ldflags("-fobjc-arc")
            if options.prefix then
                add_mflags("-include " .. path.join(TESTS, options.prefix))
            end
            add_cxxflags(table.unpack(options.cxxflags or {}))
            add_frameworks(table.unpack(frameworks or {"Foundation"}))
            add_syslinks(table.unpack(options.syslinks or {}))
            for _, package in ipairs(options.packages or {}) do
                add_packages(package)
            end
            for _, define in ipairs(options.defines or {}) do
                add_defines(define)
            end
            add_tests("default")
            on_test(function (target, opt)
                if options.arguments then
                    opt.runargs = table.join(opt.runargs or {}, options.arguments(target, TESTS))
                end
                return import("revenant.host_test", {anonymous = true}).run(target, opt)
            end)
        target_end()
    end
end

if not is_plat("iphoneos") then
    add_requires("revenant@ffmpeg", {alias = "ffmpeg"})
    host_tests("Foundation", FOUNDATION_TESTS, nil, {"Foundation"}, {syslinks = {"sqlite3"}})
    host_tests("Foundation", {session_configuration = {"NSURLSessionConfiguration.m", "RevenantCookieStorage.m"}}, nil, {"Foundation"}, {prefix = "session_configuration_prefix.h"})
    host_tests("Release", {release = {"RevenantRelease.c"}}, nil, {}, {extension = "c", defines = {'REVENANT_RELEASE="26.2"', 'REVENANT_RELEASE_BUILD="23C53"'}})
    host_tests("Installd", {version = {"RevenantInstalld.c"}}, nil, {"CoreFoundation"}, {extension = "c"})
    host_tests("CoreGraphics", {engine = {"revenant_colour.c", "revenant_colour_spaces.c"}, matching = {"CGColorMatching9.m", "revenant_colour.c", "revenant_colour_cg.c", "revenant_colour_spaces.c"}, conversion_list = {"CGColorConversionInfo10.m", "revenant_colour.c", "revenant_colour_cg.c", "revenant_colour_spaces.c"}}, nil, {"Foundation", "CoreGraphics", "CoreFoundation"}, {extension = "m"})
    host_tests("CoreFoundation", {validated_format = {"CFStringCreateStringWithValidatedFormat.m", "CFStringCreateStringWithValidatedFormatAndArguments.m", "../Foundation/NSString+ValidatedFormat.m"}}, nil, {"Foundation", "CoreFoundation"})
    host_tests("AVFoundation", {qr_decoder ={"RevenantQRCode.c", "RevenantQRECI.c"}, audio_preset = {"RevenantAudioUnitPreset.m"}}, nil, {"Foundation", "CoreImage", "CoreGraphics", "AudioToolbox"})
    host_tests("AVFoundation", {track_frame_duration = {"AVAssetTrackFrameDuration7.m"}}, nil, {"Foundation", "AVFoundation", "CoreMedia", "CoreVideo"})
    host_tests("AVFoundation", {audio_converter = {"AVAudioConverter.m"}}, nil, {"Foundation", "AVFAudio", "AudioToolbox"}, {file_defines = {["AVAudioConverter.m"] = "AVAudioConverter=RevenantUnderTestAVAudioConverter"}})
    host_tests("AVFoundation", {compressed_buffer = {"AVAudioCompressedBuffer8.m", "AVAudioBuffer8.m"}}, nil, {"Foundation", "AVFAudio", "AudioToolbox"}, {file_defines = {["AVAudioCompressedBuffer8.m"] = "AVAudioCompressedBuffer=RevenantUnderTestAVAudioCompressedBuffer"}})
    if is_arch("arm64", "x86_64") then
        host_tests("Vision", {barcode = {"VNBarcodeDecoderCore.cpp", "VNBarcodeDecoder.mm", "VNGrayscale.m"}}, nil, {"Foundation", "CoreImage", "CoreGraphics", "CoreVideo"}, {extension = "mm", packages = {"zxing-cpp"}, cxxflags = {"-std=c++20", "-Wno-deprecated-declarations"}})
        host_tests("Vision", {text = {"VNTextRecognizerCore.cpp", "VNTextRecognizer.mm", "VNGrayscale.m"}}, nil, {"Foundation", "Vision", "CoreImage", "CoreGraphics", "CoreVideo", "ImageIO"}, {extension = "mm", packages = {"tesseract", "leptonica", "tessdata"}, cxxflags = {"-std=c++20", "-Wno-deprecated-declarations"}, arguments = function (target, tests) return {path.join(tests, "data", "text"), path.join(target:pkg("tessdata"):installdir(), "share", "tessdata")} end})
    end
    host_tests("MapKit", {route_geometry = {"RevenantRouteGeometry.c"}}, nil, {"Foundation", "MapKit"})
    host_tests("MapKit", {directions_request = {"MKDirections7.m", "RevenantRouteGeometry.c"}}, nil, {"Foundation", "MapKit", "CoreLocation"}, {file_defines = {["MKDirections7.m"] = {"MKRouteStep=RevenantUnderTestMKRouteStep", "MKRoute=RevenantUnderTestMKRoute", "MKETAResponse=RevenantUnderTestMKETAResponse", "MKDirectionsResponse=RevenantUnderTestMKDirectionsResponse", "MKDirections=RevenantUnderTestMKDirections"}}})
    host_tests("Vision", {rectangle = {"VNRectangleDetector.c", "VNRectangleImage.m", "VNConstants.m"}}, nil, {"Foundation", "Vision", "CoreImage", "CoreGraphics", "CoreVideo"}, {extension = "mm"})
    host_tests("Network", {privacy = {"nw_connection.m", "nw12-core.m", "nw12-parameters.m", "nw14-privacy.m", "RevenantNWObjects.m", "RevenantNWSupport.c", "nw-default-context.c",
                                      "../TLS/RevenantTLSEngine.m", "../TLS/SecProtocolOptions13_0.m", "../TLS/SecProtocolMetadata13_0.m", "../TLS/SecObjectWrappers12_0.m", "../TLS/SecObjectWrappersIdentity12_0.m"}},
               nil, {"Foundation", "Network", "Security"}, {packages = {"boringssl"}})
    host_tests("QuartzCore", QUARTZCORE_TESTS, "UIKit", {"Foundation", "QuartzCore", "CoreGraphics", "Metal"},
               {syslinks = {"sqlite3"}, defines = {"REVENANT_HOST_BUILD"}})
    host_tests("QuartzCore", {iosurface_contents = {"CALayer+IOSurfaceContents.m"}}, "UIKit", {"Foundation", "QuartzCore", "CoreGraphics", "IOSurface"})
    host_tests("CoreMedia", {timebase = {"CMTimebase6.c"}}, nil, {"CoreMedia", "Foundation"})
    host_tests("CoreMedia", {hevc_format = {"CMVideoFormatDescriptionHEVC.m"}}, nil, {"CoreMedia", "CoreVideo", "Foundation"}, {extension = "c"})
    host_tests("CoreHaptics", {corehaptics = {"CHHapticConstants.m", "CHHapticDeviceCapability.m", "CHHapticEngine.m", "CHHapticEvent.m",
                                                "CHHapticParameter.m", "CHHapticPattern.m", "CHHapticPatternPlayer.m", "../libSystem/RevenantVibration.m"}},
               nil, {"Foundation", "CoreHaptics"},
               {defines = {"REVENANT_HOST_BUILD"}, test_sources = {"corehaptics_oracle.m"}})
    host_tests("CoreText", CORETEXT_TESTS, nil, {"CoreText", "CoreGraphics", "Foundation"})
    host_tests("SceneKit", SCENEKIT_TESTS, nil, {"SceneKit", "Foundation", "QuartzCore", "OpenAL", "AudioToolbox", "AVFoundation"})
    
    host_tests("PassKit", {payment_network = {"PKPaymentNetworks8.m"}})
    host_tests("Intents", {message_types = {"RevenantIntents10.m", "coding/RevenantCoding.m"}, object = {"RevenantIntents120.m", "RevenantIntentsResolution.m", "coding/RevenantCoding.m"}, result = {"RevenantIntents120.m", "RevenantIntentsResolution.m", "coding/RevenantCoding.m"}, calls ={"RevenantIntentsCalls110.m", "coding/RevenantCoding.m"}}, nil, {"Foundation", "Intents"}, {defines = {"REVENANT_HOST_BUILD"}})
    host_tests("Metal", {binary_archive = {"RevenantMetalBinaryArchive.m"}}, nil, {"Foundation", "Metal"}, {defines = {"REVENANT_HOST_BUILD"}})
    host_tests("MetalPerformanceShaders", {bilinear = {"RevenantMPSBilinear.c"}}, nil, {}, {extension = "c"})
    host_tests("CoreImage", {render_destination = {"CIRenderDestination11.m"}}, "Graphics", {"Foundation", "CoreImage", "CoreGraphics", "CoreVideo", "IOSurface", "Metal", "OpenGL"}, {defines = {"REVENANT_HOST_BUILD"}})
    host_tests("CoreImage", {orientation = {}}, "Graphics", {"Foundation", "CoreImage", "CoreGraphics"})
    host_tests("CoreImage", {color = {"CIColor10.m"}}, "Graphics", {"Foundation", "CoreImage", "CoreGraphics"})
    host_tests("CoreImage", {context_init = {"CIContextInitWithOptions.m"}}, "Graphics", {"Foundation", "CoreImage", "CoreGraphics"}, {defines = {"REVENANT_HOST_BUILD"}})
    host_tests("VideoToolbox", {conversion = {"VTCreateCGImage9_0.m", "VTConvertBiPlanar.c"}, hardware = {"VTIsHardwareDecodeSupported11_0.m"}}, nil, {"VideoToolbox", "CoreMedia", "CoreVideo", "CoreGraphics", "Foundation"}, {defines = {"REVENANT_HOST_BUILD"}})
    host_tests("VideoToolbox", {hevc = {"VTDecompressionSession8_0.m", "VTSession8_0.m", "VTDecompressionSessionHEVC.m", "VTDecodeHEVC.c", "VTConvertBiPlanar.c", "VTInterleave.c", "VTSystem.c"}}, nil, {"VideoToolbox", "CoreMedia", "CoreVideo", "CoreGraphics", "CoreFoundation", "Foundation"}, {defines = {"REVENANT_HOST_BUILD", "REVENANT_VT_FIXTURE_DIR=\"" .. path.join(os.scriptdir(), "tests", "data", "VideoToolbox") .. "\""}, packages = {"ffmpeg"}, syslinks = {"iconv"}})
    host_tests("LinkPresentation", {metadata = {"RevenantLinkPresentation.m", "RevenantLinkFetch.m", "LPLinkMetadata.m", "LPMetadataProvider.m"}}, nil, {"Foundation", "LinkPresentation"}, {defines = {"REVENANT_HOST_BUILD"}})
    host_tests("DeviceCheck", {device = {"DCDevice.m", "DCAppAttestService.m"}}, nil, {"Foundation", "DeviceCheck"}, {defines = {"REVENANT_HOST_BUILD"}})
    host_tests("WebKit", {webkit = {"WKSnapshotConfiguration.m", "WKURLSchemes.m", "WKSecurityOrigin.m"}}, nil, {"Foundation", "WebKit", "CoreGraphics"}, {defines = {"REVENANT_HOST_BUILD"}})
    host_tests("ContactsUI", {picker_logic = {"RevenantContactPickerLogic.m"}}, nil, {"Foundation", "Contacts"})
    host_tests("Photos", {image_source = {"RevenantPhotosImageSource.c"}, image_cache = {"RevenantPhotosImageCache.m"}, photo_moves = {"RevenantPhotoMoves.c"}, live_photo_request_options = {"PHLivePhotoRequestOptions.m"}})
    host_tests("PDFKit", {layout = {"RevenantPDFLayout.m"}}, nil, {"Foundation", "CoreGraphics"})
    host_tests("PDFKit", {writer = {"RevenantPDFObjects.m", "RevenantPDFImage.m", "RevenantPDFCopy.m"}}, nil, {"Foundation", "CoreGraphics", "ImageIO", "CoreText", "PDFKit", "AppKit"}, {syslinks = {"z"}})
    host_tests("VisionKit", {scan = {"RevenantDocumentScan.m", "RevenantDocumentLive.c", "RevenantDocumentWarp.c", "../Vision/VNRectangleDetector.c"}}, nil, {"Foundation", "CoreGraphics", "ImageIO"})
    host_tests("UIKit", {tightening = {"RevenantTightening.m"}, corner_path = {"RevenantCornerPath.c"}, label_background = {"RevenantLabelBackground.m"}, popover_arrow = {"RevenantPopoverArrow.c"}}, nil, {"Foundation", "CoreGraphics"})
    host_tests("UIKit", {asset_catalog = {"RevenantAssetCatalog.m"}}, nil, {"Foundation"}, {arguments = function (target, tests) return {path.join(target:autogendir(), "asset_catalog"), path.join(tests, "asset_catalog")} end})
    host_tests("UIKit", {asset_color = {"RevenantAssetColor.m", "RevenantAssetCatalog.m", "RevenantColorSpace.c"}}, nil, {"Foundation", "CoreGraphics"}, {arguments = function (target, tests) return {path.join(target:autogendir(), "asset_color"), path.join(tests, "asset_catalog")} end})
    host_tests("AuthenticationServices", {authorization = {"ASAuthorizationController.m", "ASAuthorizationPlatformPublicKeyCredentialProvider.m", "ASAuthorizationPlatformPublicKeyCredentialRequests.m", "ASAuthorizationRequest.m", "ASAuthorizationSecurityKeyPublicKeyCredentialProvider.m", "ASAuthorizationSecurityKeyPublicKeyCredentialRegistrationRequest.m", "ASAuthorizationSecurityKeyPublicKeyCredentialAssertionRequest.m", "ASConstants13_0.m", "RevenantASBridge.m", "RevenantASAppleIDButtonMetrics.m"}}, nil, {"Foundation", "AuthenticationServices", "AppKit"}, {defines = {"REVENANT_HOST_BUILD"}})
end
