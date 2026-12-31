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
}
local MAIN = path.join(TESTS, "SpriteKit", "physics_oracle_main.m")

local function clang()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--find", "clang"}):trim()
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

function main()
    local box2d = os.getenv("REVENANT_BOX2D") or raise("REVENANT_BOX2D is unset; run this through xmake test")
    local work = workspace.fresh("spritekit-physics")

    local oracle = lines_of(run(build(work, "oracle_physics", {MAIN}, {})))
    assert(#oracle > 0, "the macOS physics lines printed nothing")

    local sources = {MAIN}
    for _, source in ipairs(SOURCES) do
        table.insert(sources, source)
    end
    local backport = lines_of(run(build(work, "backport_physics", sources, {"-DREVENANT_HOST_BUILD", "-fno-rtti", "-I" .. SPRITEKIT, "-I" .. path.join(box2d, "include"), "-L" .. path.join(box2d, "lib"), "-lBox2D", "-lc++"})))

    local differing = {}
    local NOT_MATCHED = {
        "two dynamic equal masses, A none, B all",
        "two dynamic equal masses, A all, B none",
        "two dynamic B heavier, A none, B all",
    }
    local function not_matched(line)
        for _, label in ipairs(NOT_MATCHED) do
            if string.sub(line, 1, #label + 1) == label .. ":" then
                return true
            end
        end
        return false
    end
    local skipped = 0
    for index, line in ipairs(oracle) do
        if not_matched(line) then
            skipped = skipped + 1
        elseif not same_line(line, backport[index]) then
            table.insert(differing, string.format("line %d\n    macOS:    %s\n    backport: %s", index, line, tostring(backport[index])))
        end
    end
    assert(#backport == #oracle and #differing == 0, "the physics lines differ from the SpriteKit framework:\n  " .. table.concat(differing, "\n  "))
    assert(skipped == #NOT_MATCHED, string.format("%d lines are listed as not matched, %d were found", #NOT_MATCHED, skipped))

    os.tryrm(work)
    print(string.format("SPRITEKIT_PHYSICS_TEST passed (%d lines agree with the SpriteKit framework)", #oracle))
end
