local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local SPRITEKIT = path.join(BACKPORTS, "src", "SpriteKit")
local SOURCES = {
    path.join(SPRITEKIT, "SKAction8.m"),
    path.join(SPRITEKIT, "SKActionEngine8.m"),
}
local MAIN = path.join(TESTS, "SpriteKit", "actions_more_main.m")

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

local TOLERANCE = 1e-5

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
            if math.abs(a - b) > TOLERANCE then
                return false
            end
        elseif word ~= actual_words[index] then
            return false
        end
    end
    return true
end

function main()
    local work = workspace.fresh("spritekit-actions-more")

    local oracle = lines_of(run(build(work, "oracle_more", {MAIN}, {})))
    assert(#oracle > 0, "the macOS action frames printed nothing")

    local sources = {MAIN}
    for _, source in ipairs(SOURCES) do
        table.insert(sources, source)
    end
    local backport = lines_of(run(build(work, "backport_more", sources, {"-DREVENANT_HOST_BUILD", "-I" .. SPRITEKIT})))

    local differing = {}
    for index, line in ipairs(oracle) do
        if not same_line(line, backport[index]) then
            table.insert(differing, string.format("line %d\n    macOS:    %s\n    backport: %s", index, line, tostring(backport[index])))
        end
    end
    assert(#backport == #oracle and #differing == 0, "the SKAction frames differ from the SpriteKit framework:\n  " .. table.concat(differing, "\n  "))

    local unbuilt_main = path.join(TESTS, "SpriteKit", "actions_unbuilt_main.m")
    local unbuilt_program = build(work, "backport_unbuilt", {unbuilt_main, table.unpack(SOURCES)}, {"-DREVENANT_HOST_BUILD", "-I" .. SPRITEKIT})
    local report = os.iorunv("/bin/sh", {"-c", unbuilt_program .. " 2>&1"})
    local function count(text, needle)
        local total = 0
        for _ in string.gmatch(text, needle) do
            total = total + 1
        end
        return total
    end
    assert(count(report, "unbuilt actions done") == 1, "the unbuilt actions did not run to the end:\n" .. report)
    assert(count(report, "playSoundFileNamed") == 1, "playSoundFileNamed must report itself exactly once, the output was:\n" .. report)
    assert(count(report, "changeChargeTo") == 1, "changeChargeTo must report itself exactly once, the output was:\n" .. report)

    os.tryrm(work)
    print(string.format("SPRITEKIT_ACTIONS_MORE_TEST passed (%d lines agree with the SpriteKit framework)", #oracle))
end
