if is_plat("iphoneos") then
    includes("packages")
    return
end

local here = os.scriptdir()
add_requires("revenant@swift-collections 1.1.6", {alias = "swift-collections"})
add_requires("revenant@swift-foundation-icu 6.4.0", {alias = "swift-foundation-icu"})
add_requires("revenant@swift-syntax", {alias = "swift-syntax", host = true, private = true})
add_requires("revenant@swift-data-macros", {alias = "swift-data-macros"})
add_requires("revenant@tipkit-macros", {alias = "tipkit-macros"})
add_requires("revenant@appintents-macros", {alias = "appintents-macros"})
add_requires("toolchain@ld64", {alias = "ld64"})
add_requires("toolchain@ldid 2.1.5-procursus7+23.gaf86971", {alias = "ldid"})
add_requires("toolchain@iphoneos-sdk 26.2", {alias = "iphoneos-sdk"})
add_requires("toolchain@llvm 21.1.6", {alias = "llvm"})
add_requires("toolchain@bazel 9.3.3", {alias = "bazel", system = false})
add_requires("toolchain@cctools-lipo 1030.6.3", {alias = "lipo", system = false})
add_requires("toolchain@cctools-strip 1030.6.3", {alias = "strip", system = false})
add_requires("toolchain@render-png", {alias = "render-png", system = false})
add_requires("toolchain@resvg 0.50.0", {alias = "resvg", system = false})

local packages = {"ld64", "ldid", "iphoneos-sdk", "llvm", "strip"}

suites("revenant_toolchain_light", {"os_log_fallback_test", "host_load_test", "package_imports_test", "generated_files_test", "document_paths_test", "requirements_test", "forwarded_configurations_test", "swift_runtime_sources_test", "swift_foundation_sources_test", "swift_foundation_host_test", "swift_data_macros_test", "tipkit_macros_test", "appintents_macros_test", "musickit_test", "storekit_test", "activitykit_test", "contactsui_test", "cloudkit_test", "swiftdata_test", "translation_test", "authenticationservices_test"}, {}, nil, {musickit_test = {"iphoneos-sdk"}, storekit_test = {"iphoneos-sdk"}, activitykit_test = {"iphoneos-sdk"}, contactsui_test = {"iphoneos-sdk"}, cloudkit_test = {"iphoneos-sdk"}, swiftdata_test = {"iphoneos-sdk"}, translation_test = {"iphoneos-sdk"}, authenticationservices_test = {"iphoneos-sdk"}}, here)
suites("revenant_toolchain_packages", {"application_test", "dyld_test", "operators_test", "shared_runtime_test"}, packages, nil, {}, here)
suites("revenant_toolchain_bazel", {"bazel_test"}, packages, nil, {bazel_test = {"bazel"}}, here)
suites("revenant_toolchain_asset_catalog", {"asset_catalog_test"}, {}, nil, {asset_catalog_test = {"render-png", "resvg"}}, here)
if get_config("tests") == "device" then
    suites("revenant_toolchain_device", {"bazel_imports_test"}, packages, "device", {bazel_imports_test = {"bazel"}}, here)
    suites("revenant_toolchain_device", {"bazel_metal_test"}, packages, "device", {bazel_metal_test = {"bazel"}}, here)
    suites("revenant_toolchain_device", {"swift_sdk_test"}, packages, "device", {}, here)
end
