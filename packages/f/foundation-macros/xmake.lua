package("foundation-macros")
    set_homepage("https://github.com/revenant-ios/swift-foundation")
    set_description("FoundationMacros of swift-foundation: the host plugin the compiler expands #Predicate, #Expression and #bundle through, built with upstream's CMake against revenant@swift-syntax")
    set_license("Apache-2.0")
    set_policy("package.strict_compatibility", true)

    add_urls("https://github.com/revenant-ios/swift-foundation/archive/c829d2350a9398f0b3848b037e6e9ba0ba38ed3f.tar.gz")
    add_versions("6.4.0", "df4c8e64fcf997d9b15beff89b227f73117ff50e3839055dc3e4c8724a2562ca")
    add_deps("cmake", "ninja", {kind = "binary"})

    on_load(function (package)
        package:add("deps", "revenant@swift-syntax", {alias = "swift-syntax", host = true, private = true})
    end)

    on_install("macosx", function (package)
        local cmake = import("lib.detect.find_tool")("cmake")
        local ninja = import("lib.detect.find_tool")("ninja")
        local syntax = path.join(package:dep("swift-syntax"):installdir("build"), "cmake", "modules")
        local sdk = os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
        local swiftc = os.iorunv("xcrun", {"--find", "swiftc"}):trim()
        local build = path.absolute("build_revenant")
        os.vrunv(cmake.program, {"-G", "Ninja", "-S", path.join("Sources", "FoundationMacros"), "-B", build,
                                 "-DCMAKE_MAKE_PROGRAM=" .. ninja.program,
                                 "-DCMAKE_BUILD_TYPE=Release", "-DCMAKE_OSX_SYSROOT=" .. sdk,
                                 "-DCMAKE_Swift_COMPILER=" .. swiftc,
                                 "-DFoundationMacros_BuildLocalExecutable=YES",
                                 "-DCMAKE_Swift_FLAGS=-DFOUNDATION_OVERLAY",
                                 "-DSwiftSyntax_DIR=" .. syntax})
        os.vrunv(cmake.program, {"--build", build})
        os.cp(path.join(build, "bin", "FoundationMacros"), package:installdir("bin"))
        os.cp("LICENSE.md", package:installdir("share"))
        package:setenv("REVENANT_SWIFT_PLUGINS", package:installdir("bin"))
        print("%s: %s installed in %s", package:name(), package:version_str(), package:installdir())
    end)
