local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local SPRITEKIT = path.join(BACKPORTS, "src", "SpriteKit")
local APPLE = path.join(TESTS, "SpriteKit", "atlas_apple_main.m")
local BACKPORT = path.join(TESTS, "SpriteKit", "atlas_backport_main.m")
local LOADER = path.join(SPRITEKIT, "SKTextureAtlas8.m")

local function clang()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--find", "clang"}):trim()
end

local function macos_sdk()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
end

local function sorted_metadata(text)
    local lines = {}
    for line in string.gmatch(text, "([^\n]+)") do
        if not string.find(line, "^atlas names") and not string.find(line, "^20") then
            table.insert(lines, line)
        end
    end
    table.sort(lines)
    return table.concat(lines, "\n")
end

function main()
    local work = workspace.fresh("spritekit-atlas")
    local apple = path.join(work, "atlas_apple")
    local backport = path.join(work, "atlas_backport")
    local flags = {"-fobjc-arc", "-w", "-isysroot", macos_sdk(), "-I", SPRITEKIT, "-framework", "Foundation", "-framework", "AppKit", "-framework", "Metal", "-framework", "ImageIO", "-framework", "SpriteKit", "-framework", "CoreGraphics"}
    os.vrunv(clang(), table.join(flags, {APPLE, "-o", apple}))
    os.vrunv(clang(), {"-fobjc-arc", "-w", "-isysroot", macos_sdk(), "-I", SPRITEKIT, "-DREVENANT_HOST_BUILD", "-framework", "Foundation", BACKPORT, LOADER, "-o", backport})
    os.vrunv(apple, {"generate", work})
    local oracle = os.iorunv(path.join(work, "atlas_apple"), {"metadata"}, {curdir = work})
    local ours = os.iorunv(backport, {path.join(work, "frames.atlasc", "frames.plist")})
    local expected = sorted_metadata(oracle)
    local actual = sorted_metadata(ours)
    assert(#expected > 0, "Apple's SKTextureAtlas printed no frames:\n" .. oracle)
    assert(expected == actual, "the backport's frames differ from Apple's SKTextureAtlas:\n--- Apple\n" .. expected .. "\n--- backport\n" .. actual)
    os.tryrm(work)
    local frames = 0
    for _ in string.gmatch(expected, "[^\n]+") do
        frames = frames + 1
    end
    print("SPRITEKIT_ATLAS_TEST passed (" .. frames .. " frames: names, sizes and normalised rects agree with SpriteKit)")
end
