package("swift-data-macros")
    set_homepage("https://github.com/revenant-ios/revenant/tree/main/frameworks/Backports")
    set_description("SwiftDataMacros: the host plugin that the SwiftData macros of the port expand through (@Model, @ModelActor, @Attribute, @Relationship, @Transient, #Unique, #Index), built for the host from frameworks/Backports/src/SwiftDataMacros against revenant@swift-syntax")
    set_license("Apache-2.0")
    set_policy("package.strict_compatibility", true)
    add_deps("cmake", "ninja", {kind = "binary"})

    on_load(function (package)
        package:add("deps", "revenant@swift-syntax", {alias = "swift-syntax", host = true, private = true})
    end)

    on_install("macosx", function (package)
        local cmake = import("lib.detect.find_tool")("cmake")
        local ninja = import("lib.detect.find_tool")("ninja")
        local source = path.translate(path.join(package:scriptdir(), "..", "..", "..", "frameworks", "Backports", "src", "SwiftDataMacros"))
        local syntax = path.join(package:dep("swift-syntax"):installdir("build"), "cmake", "modules")
        local syntax_source = package:dep("swift-syntax"):installdir("src")
        local sdk = os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
        local swiftc = os.iorunv("xcrun", {"--find", "swiftc"}):trim()
        local build = package:installdir("build")
        os.vrunv(cmake.program, {"-G", "Ninja", "-S", source, "-B", build,
                                 "-DCMAKE_MAKE_PROGRAM=" .. ninja.program,
                                 "-DCMAKE_BUILD_TYPE=Release", "-DCMAKE_OSX_SYSROOT=" .. sdk,
                                 "-DCMAKE_Swift_COMPILER=" .. swiftc,
                                 "-DSwiftSyntax_DIR=" .. syntax,
                                 "-DSWIFT_SYNTAX_SOURCE=" .. syntax_source})
        os.vrunv(cmake.program, {"--build", build})
        os.vrunv(cmake.program, {"--install", build, "--prefix", package:installdir()})
        package:setenv("REVENANT_SWIFT_PLUGINS", package:installdir("bin"))
        print("%s: %s installed in %s", package:name(), package:version_str(), package:installdir())
    end)
