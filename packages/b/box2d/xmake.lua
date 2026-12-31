package("box2d")
    set_homepage("https://box2d.org")
    set_description("Box2D 2.2.1 at 6a032e9d (the released 2.2.1 sources, patched in the revenant-ios fork's patched/2.2.1 branch: a contact can make one side unresponsive, the linear slop, the restitution velocity threshold and the chain clone radius are world settings), as a static library whose every symbol is hidden, for the image that links it in")
    set_license("zlib")
    set_policy("package.strict_compatibility", true)

    add_urls("https://github.com/revenant-ios/box2d/archive/6a032e9dbc6536c3cbf580eaec5dff5e03ada2d9.tar.gz")
    add_versions("2.2.1-patched", "3bd98a916fbc14f5ad1f663d4cbbb6b4484ce652e5d85ae25e0b54cc0b7edfb4")
    add_links("Box2D")

    local FLAGS = {"-Os", "-fvisibility=hidden", "-fvisibility-inlines-hidden", "-fno-exceptions", "-fno-rtti"}

    on_install("iphoneos", function (package)
        local toolchain = assert(package:toolchains(), "box2d is built with the apple-ios toolchain")[1]
        toolchain:load()
        local target = {"-target", package:arch() .. "-apple-ios", "-miphoneos-version-min=" .. toolchain:config("deployment"),
                        "-isysroot", toolchain:config("sdkdir"), "-I" .. os.curdir()}
        local objects = {}
        for _, source in ipairs(os.files(path.join("Box2D", "**.cpp"))) do
            local object = path.absolute(path.join("objects", (path.relative(source, "Box2D"):gsub("[/\\]", "_")) .. ".o"))
            os.mkdir(path.directory(object))
            os.vrunv(toolchain:tool("cxx"), table.join(target, FLAGS, {"-c", source, "-o", object}))
            table.insert(objects, object)
        end
        table.sort(objects)
        os.vrunv("xcrun", table.join({"libtool", "-static", "-o", path.join(package:installdir("lib"), "libBox2D.a")}, objects))
        for _, header in ipairs(os.files(path.join("Box2D", "**.h"))) do
            os.vcp(header, path.join(package:installdir("include"), path.directory(header)) .. "/")
        end
        os.vcp("License.txt", package:installdir("licenses"))
    end)

    on_install("macosx", function (package)
        local sdk = os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
        local compiler = os.iorunv("xcrun", {"--sdk", "macosx", "--find", "clang++"}):trim()
        local target = {"-arch", package:arch(), "-mmacosx-version-min=11.0", "-isysroot", sdk, "-I" .. os.curdir()}
        local objects = {}
        for _, source in ipairs(os.files(path.join("Box2D", "**.cpp"))) do
            local object = path.absolute(path.join("objects", (path.relative(source, "Box2D"):gsub("[/\\]", "_")) .. ".o"))
            os.mkdir(path.directory(object))
            os.vrunv(compiler, table.join(target, FLAGS, {"-c", source, "-o", object}))
            table.insert(objects, object)
        end
        table.sort(objects)
        os.vrunv("xcrun", table.join({"libtool", "-static", "-o", path.join(package:installdir("lib"), "libBox2D.a")}, objects))
        for _, header in ipairs(os.files(path.join("Box2D", "**.h"))) do
            os.vcp(header, path.join(package:installdir("include"), path.directory(header)) .. "/")
        end
        os.vcp("License.txt", package:installdir("licenses"))
    end)
