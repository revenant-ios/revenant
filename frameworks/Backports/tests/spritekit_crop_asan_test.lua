local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local SPRITEKIT = path.join(BACKPORTS, "src", "SpriteKit")
local MAIN = path.join(TESTS, "SpriteKit", "crop_asan_main.m")
local SOURCES = {
    path.join(SPRITEKIT, "SKRender8.m"),
    path.join(SPRITEKIT, "SKRaster8.m"),
    path.join(SPRITEKIT, "SKCamera8.m"),
    path.join(SPRITEKIT, "SKNodeTransform8.m"),
}

local function clang()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--find", "clang"}):trim()
end

local function macos_sdk()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
end

function main()
    local work = workspace.fresh("spritekit-crop-asan")
    local program = path.join(work, "crop_asan")
    local flags = {"-fsanitize=address", "-g", "-O1", "-fobjc-arc", "-w", "-isysroot", macos_sdk(), "-I", SPRITEKIT, "-DREVENANT_HOST_BUILD",
                   "-framework", "Foundation", "-framework", "AppKit", "-framework", "SpriteKit", "-framework", "CoreGraphics", "-framework", "CoreText"}
    os.vrunv(clang(), table.join(flags, {MAIN}, SOURCES, {"-o", program}))
    local output = os.iorunv(program, {})
    assert(string.find(output, "CROPASAN pass 0 groups 120 runs 520", 1, true), "the draw list of 40 crops nested 3 deep was not built:\n" .. output)
    assert(string.find(output, "CROPASAN pass 1 groups 120 runs 520", 1, true), "the second build of the same scene differs:\n" .. output)
    os.tryrm(work)
    print("SPRITEKIT_CROP_ASAN_TEST passed (40 crops nested 3 deep, built twice under AddressSanitizer without an error)")
end
