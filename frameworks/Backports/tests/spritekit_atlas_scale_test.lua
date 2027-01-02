local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local SPRITEKIT = path.join(BACKPORTS, "src", "SpriteKit")
local APPLE = path.join(TESTS, "SpriteKit", "atlas_scale_apple_main.m")
local BACKPORT = path.join(TESTS, "SpriteKit", "atlas_backport_main.m")
local LOADER = path.join(SPRITEKIT, "SKTextureAtlas8.m")

local function clang()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--find", "clang"}):trim()
end

local function macos_sdk()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
end

local function backport_names(text)
    local names = {}
    for line in string.gmatch(text, "([^\n]+)") do
        local name = string.match(line, "^(%S+) size ")
        if name then
            table.insert(names, name)
        end
    end
    table.sort(names)
    return table.concat(names, ",")
end

function main()
    local work = workspace.fresh("spritekit-atlas-scale")
    local apple = path.join(work, "atlas_scale_apple")
    local backport = path.join(work, "atlas_backport")
    os.vrunv(clang(), {"-fobjc-arc", "-w", "-isysroot", macos_sdk(), "-I", SPRITEKIT, "-framework", "Foundation", "-framework", "AppKit", "-framework", "ImageIO", "-framework", "SpriteKit", "-framework", "CoreGraphics", APPLE, "-o", apple})
    os.vrunv(clang(), {"-fobjc-arc", "-w", "-isysroot", macos_sdk(), "-I", SPRITEKIT, "-DREVENANT_HOST_BUILD", "-framework", "Foundation", BACKPORT, LOADER, "-o", backport})
    os.iorunv(apple, {"generate", work})
    local oracle = os.iorunv(apple, {}, {curdir = work})
    local ours = os.iorunv(backport, {path.join(work, "scale.atlasc", "scale.plist")})
    local expected = string.match(oracle, "names ([^\n]+)")
    assert(expected ~= nil, "SpriteKit printed no names:\n" .. oracle)
    local actual = backport_names(ours)
    local sortedExpected = {}
    for name in string.gmatch(expected, "[^,]+") do
        table.insert(sortedExpected, name)
    end
    table.sort(sortedExpected)
    assert(table.concat(sortedExpected, ",") == actual, "the backport lists " .. actual .. ", SpriteKit lists " .. table.concat(sortedExpected, ","))
    os.tryrm(work)
    print("SPRITEKIT_ATLAS_SCALE_TEST passed (aliases and @2x frames are listed as SpriteKit lists them)")
end
