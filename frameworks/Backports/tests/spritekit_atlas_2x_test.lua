local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local SPRITEKIT = path.join(BACKPORTS, "src", "SpriteKit")
local APPLE = path.join(TESTS, "SpriteKit", "atlas2x_apple_main.m")
local BACKPORT = path.join(TESTS, "SpriteKit", "atlas_backport_main.m")
local LOADER = path.join(SPRITEKIT, "SKTextureAtlas8.m")
local SELECT_NAMES = {"f", "g", "k", "k@2x", "k@2x.png", "k@2x~iphone.png", "k@2x~ipad.png", "f@3x.png", "g@3x.png"}

local function clang()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--find", "clang"}):trim()
end

local function macos_sdk()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
end

local function lines(text)
    local out = {}
    for line in string.gmatch(text, "([^\n]+)") do
        table.insert(out, line)
    end
    return out
end

local function sorted(list)
    table.sort(list)
    return list
end

local function split_apple(text)
    local frames2x, ladder, select = {}, {}, {}
    for _, line in ipairs(lines(text)) do
        local first, rest = string.match(line, "^(%S+) (.*)$")
        if first == "frames2x" then
            table.insert(frames2x, rest)
        elseif first == "ladder" then
            table.insert(ladder, rest)
        elseif first == "select" then
            table.insert(select, line)
        end
    end
    return sorted(frames2x), sorted(ladder), sorted(select)
end

local function diff(expected, actual)
    local problems = {}
    if #expected ~= #actual then
        table.insert(problems, string.format("%d lines from SpriteKit, %d from the backport", #expected, #actual))
    end
    for i = 1, math.max(#expected, #actual) do
        if expected[i] ~= actual[i] then
            table.insert(problems, "SpriteKit: " .. tostring(expected[i]) .. " | backport: " .. tostring(actual[i]))
        end
    end
    return problems
end

local function contains(text, line)
    return string.find(text, line, 1, true) ~= nil
end

function main()
    local work = workspace.fresh("spritekit-atlas-2x")
    local apple = path.join(work, "atlas2x_apple")
    local backport = path.join(work, "atlas_backport")
    local sdk = macos_sdk()
    os.vrunv(clang(), {"-fobjc-arc", "-w", "-isysroot", sdk, "-I", SPRITEKIT, "-framework", "Foundation", "-framework", "AppKit", "-framework", "ImageIO", "-framework", "Metal", "-framework", "SpriteKit", APPLE, "-o", apple})
    os.vrunv(clang(), {"-fobjc-arc", "-w", "-isysroot", sdk, "-I", SPRITEKIT, "-DREVENANT_HOST_BUILD", "-framework", "Foundation", BACKPORT, LOADER, "-o", backport})
    os.iorunv(apple, {"generate", work})
    local oracle = os.iorunv(apple, {"metadata"}, {curdir = work})
    local frames2x, ladder, selected = split_apple(oracle)
    assert(#frames2x == 3 and #ladder == 6 and #selected == #SELECT_NAMES, "SpriteKit printed " .. #frames2x .. " @2x lines, " .. #ladder .. " ladder lines and " .. #selected .. " selections")

    local frames2xPlist = path.join(work, "frames2x.atlasc", "frames2x.plist")
    local ladderPlist = path.join(work, "ladder.atlasc", "ladder.plist")
    local ours2x = sorted(lines(os.iorunv(backport, {frames2xPlist})))
    local oursLadder = sorted(lines(os.iorunv(backport, {ladderPlist})))
    local selectArgs = {ladderPlist, "select", "2", "-"}
    for _, name in ipairs(SELECT_NAMES) do
        table.insert(selectArgs, name)
    end
    local oursSelect = sorted(lines(os.iorunv(backport, selectArgs)))

    local problems = diff(frames2x, ours2x)
    for _, problem in ipairs(diff(ladder, oursLadder)) do
        table.insert(problems, problem)
    end
    for _, problem in ipairs(diff(selected, oursSelect)) do
        table.insert(problems, problem)
    end
    assert(#problems == 0, "the @2x atlas does not agree with SpriteKit:\n" .. table.concat(problems, "\n"))

    local broken = {table.unpack(frames2x)}
    broken[1] = string.gsub(broken[1], "size %d+ %d+", "size 99 99", 1)
    assert(#diff(broken, ours2x) > 0, "the comparison did not detect a changed size (negative control)")

    local rules = {
        {scale = "1", device = "-", names = {"k", "f"}, expect = {"select k size 10 10 ", "select f size 16 16 "}},
        {scale = "2", device = "~ipad", names = {"k"}, expect = {"select k size 30 30 "}},
        {scale = "2", device = "~iphone", names = {"k"}, expect = {"select k size 20 20 "}},
    }
    for _, rule in ipairs(rules) do
        local args = {ladderPlist, "select", rule.scale, rule.device}
        for _, name in ipairs(rule.names) do
            table.insert(args, name)
        end
        local text = os.iorunv(backport, args)
        for _, want in ipairs(rule.expect) do
            assert(contains(text, want), "scale " .. rule.scale .. " device " .. rule.device .. " should select " .. want .. "got:\n" .. text)
        end
    end

    os.tryrm(work)
    print("SPRITEKIT_ATLAS_2X_TEST passed (@2x sizes and rects, ladder selection as SpriteKit on a 2x screen; 1x and iPad rules are the backport's own)")
end
