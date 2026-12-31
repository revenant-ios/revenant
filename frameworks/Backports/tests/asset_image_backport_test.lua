local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local SRC = path.join(BACKPORTS, "src")
local UIKIT = path.join(SRC, "UIKit")
local COMPRESSION = path.join(SRC, "Compression")
local workspace = import("revenant.workspace", {anonymous = true})

local CODECS = {{name = "lzfse", variable = "REVENANT_LZFSE"}, {name = "lz4", variable = "REVENANT_LZ4"}, {name = "xz", variable = "REVENANT_XZ"}}

local function codec_flags()
    local flags = {}
    for _, codec in ipairs(CODECS) do
        local installed = assert(os.getenv(codec.variable), "the test runs with the " .. codec.name .. " package, as xmake test does")
        table.insert(flags, "-I" .. path.join(installed, "include"))
        table.join2(flags, os.files(path.join(installed, "lib", "*.a")))
    end
    return flags
end

local function clang()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--find", "clang"}):trim()
end

local function macos_sdk()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
end

local function shim(work)
    local include = path.join(work, "include")
    os.mkdir(path.join(include, "zlib"))
    os.cp(path.join(macos_sdk(), "usr", "include", "zlib.h"), path.join(include, "zlib", "zlib.h"))
    return include
end

local function run()
    local work = workspace.fresh("asset-image")
    local program = path.join(work, "asset_image_test")
    local sources = {
        path.join(TESTS, "UIKit", "asset_image_test.m"),
        path.join(UIKIT, "RevenantAssetImage.m"),
        path.join(UIKIT, "RevenantAssetCatalog.m"),
        path.join(UIKIT, "RevenantAssetStream.m"),
        path.join(UIKIT, "RevenantAssetDeepmap.m"),
        path.join(COMPRESSION, "CompressionBuffer.c"),
    }
    local flags = {"-fobjc-arc", "-O1", "-Wno-deprecated-declarations", "-DREVENANT_GATEWAY", "-isysroot", macos_sdk(),
                   "-I" .. shim(work), "-I" .. path.join(TESTS, "Foundation"), "-I" .. path.join(TESTS, "UIKit"),
                   "-I" .. UIKIT, "-I" .. COMPRESSION}
    table.join2(flags, codec_flags())
    table.join2(flags, {"-lz", "-framework", "Foundation", "-framework", "CoreGraphics", "-framework", "ImageIO"})
    os.vrunv(clang(), table.join(sources, flags, {"-o", program}))
    local output = os.iorunv(program, {work, path.join(TESTS, "UIKit", "asset_image")})
    local checks, failures = output:match("checks=(%d+) failures=(%d+)")
    assert(checks and failures == "0" and tonumber(checks) > 30, "the image checks did not all pass:\n" .. output)
    print(output)
    os.tryrm(work)
    print("ASSET_IMAGE_BACKPORT_TEST passed")
end

function main()
    run()
end
