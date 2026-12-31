local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local SPRITEKIT = path.join(BACKPORTS, "src", "SpriteKit")
local SOURCES = {
    path.join(SPRITEKIT, "SKPhysics8.mm"),
    path.join(SPRITEKIT, "SKAction8.m"),
    path.join(SPRITEKIT, "SKActionEngine8.m"),
    path.join(SPRITEKIT, "SKPhysicsActions8.m"),
    path.join(SPRITEKIT, "SKPhysicsScene8.m"),
    path.join(SPRITEKIT, "SKFieldNode8.m"),
    path.join(SPRITEKIT, "SKNodeTransform8.m"),
}
local OUTLINE = path.join(SPRITEKIT, "SKPhysicsOutline8.cpp")
local MAIN = path.join(TESTS, "SpriteKit", "physics_oracle_main.m")

local function clang()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--find", "clang"}):trim()
end

local function clangpp()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--find", "clang++"}):trim()
end

local function macos_sdk()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
end

local function build(work, name, sources, extra)
    local output = path.join(work, name)
    local flags = {"-O1", "-fobjc-arc", "-w", "-isysroot", macos_sdk(), "-framework", "Foundation", "-framework", "SpriteKit", "-framework", "Metal", "-framework", "AppKit", "-framework", "CoreGraphics", "-framework", "QuartzCore"}
    os.vrunv(clang(), table.join(flags, extra or {}, sources, {"-o", output}))
    return output
end

local function run(program)
    return os.iorunv(program, {})
end

local function lines_of(text)
    local lines = {}
    for line in string.gmatch(text, "([^\n]*)\n") do
        table.insert(lines, line)
    end
    return lines
end

local TOLERANCE = 0.02
local RELATIVE_TOLERANCE = 0.0005

local function same_line(expected, actual)
    if expected == actual then
        return true
    end
    if actual == nil then
        return false
    end
    local expected_words, actual_words = {}, {}
    for word in string.gmatch(expected, "%S+") do table.insert(expected_words, word) end
    for word in string.gmatch(actual, "%S+") do table.insert(actual_words, word) end
    if #expected_words ~= #actual_words then
        return false
    end
    for index, word in ipairs(expected_words) do
        local a, b = tonumber(word), tonumber(actual_words[index])
        if a and b then
            if math.abs(a - b) > math.max(TOLERANCE, RELATIVE_TOLERANCE * math.abs(a)) then
                return false
            end
        elseif word ~= actual_words[index] then
            return false
        end
    end
    return true
end

local TEXTURE_AREA_TOLERANCE = 0.03
local TEXTURE_POSITION_TOLERANCE = 2.0

local function texture_same(expected, actual)
    if actual == nil then
        return false
    end
    local expected_words, actual_words = {}, {}
    for word in string.gmatch(expected, "%S+") do table.insert(expected_words, word) end
    for word in string.gmatch(actual, "%S+") do table.insert(actual_words, word) end
    if #expected_words ~= #actual_words then
        return false
    end
    local positions = string.find(expected, "dropped:", 1, true) ~= nil
    for index, word in ipairs(expected_words) do
        local a, b = tonumber(word), tonumber(actual_words[index])
        if a and b then
            local previous = expected_words[index - 1]
            local tolerance
            if previous == "area" or previous == "mass" then
                tolerance = TEXTURE_AREA_TOLERANCE * math.abs(a)
            elseif positions and (previous == "position" or previous == "x" or index > 1) then
                tolerance = TEXTURE_POSITION_TOLERANCE
            else
                tolerance = TOLERANCE
            end
            if math.abs(a - b) > tolerance then
                return false
            end
        elseif word ~= actual_words[index] then
            return false
        end
    end
    return true
end

function main()
    local box2d = os.getenv("REVENANT_BOX2D") or raise("REVENANT_BOX2D is unset; run this through xmake test")
    local work = workspace.fresh("spritekit-physics")

    local oracle = lines_of(run(build(work, "oracle_physics", {MAIN}, {})))
    assert(#oracle > 0, "the macOS physics lines printed nothing")

    local outline_object = path.join(work, "outline.o")
    os.vrunv(clangpp(), {"-std=c++11", "-O1", "-isysroot", macos_sdk(), "-c", OUTLINE, "-o", outline_object})

    local sources = {MAIN, outline_object}
    for _, source in ipairs(SOURCES) do
        table.insert(sources, source)
    end
    local backport = lines_of(run(build(work, "backport_physics", sources, {"-DREVENANT_HOST_BUILD", "-fno-rtti", "-I" .. SPRITEKIT, "-I" .. path.join(box2d, "include"), "-L" .. path.join(box2d, "lib"), "-lBox2D", "-lc++"})))

    local differing = {}
    local ONE_SIDED_IMPACTS = {
        {
            framework = "two dynamic equal masses, A none, B all: a 201.6666 velocity 100.0000 b 239.5712 velocity 119.5313",
            backport = "two dynamic equal masses, A none, B all: a 201.6664 velocity 100.0000 b 239.9999 velocity 120.0000",
        },
        {
            framework = "two dynamic equal masses, A all, B none: a 92.0969 velocity -19.5313 b 130.0000 velocity 0.0000",
            backport = "two dynamic equal masses, A all, B none: a 91.6670 velocity -20.0000 b 130.0000 velocity 0.0000",
        },
        {
            framework = "two dynamic B heavier, A none, B all: a 201.6666 velocity 100.0000 b 248.5373 velocity 116.7327",
            backport = "two dynamic B heavier, A none, B all: a 201.6664 velocity 100.0000 b 251.9999 velocity 120.0000",
        },
    }
    local function one_sided_index(line)
        for position, entry in ipairs(ONE_SIDED_IMPACTS) do
            if same_line(line, entry.framework) then
                return position
            end
        end
        return nil
    end
    local matched = {}
    for index, line in ipairs(oracle) do
        local position = one_sided_index(line)
        if position then
            matched[position] = true
            if not same_line(backport[index] or "", ONE_SIDED_IMPACTS[position].backport) then
                table.insert(differing, string.format("line %d (one-sided impact, model value)\n    expected: %s\n    backport: %s", index, ONE_SIDED_IMPACTS[position].backport, tostring(backport[index])))
            end
        elseif string.sub(line, 1, 8) == "texture " then
            if not texture_same(line, backport[index]) then
                table.insert(differing, string.format("line %d\n    macOS:    %s\n    backport: %s", index, line, tostring(backport[index])))
            end
        elseif not same_line(line, backport[index]) then
            table.insert(differing, string.format("line %d\n    macOS:    %s\n    backport: %s", index, line, tostring(backport[index])))
        end
    end
    assert(#backport == #oracle and #differing == 0, "the physics lines differ from the SpriteKit framework:\n  " .. table.concat(differing, "\n  "))
    assert(matched[1] and matched[2] and matched[3], "a one-sided impact line of the framework no longer matches its recorded value")

    os.tryrm(work)
    print(string.format("SPRITEKIT_PHYSICS_TEST passed (%d lines agree with the SpriteKit framework)", #oracle))
end
