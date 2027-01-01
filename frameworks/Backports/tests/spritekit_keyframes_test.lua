local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local SOURCES = {
    path.join(BACKPORTS, "src", "SpriteKit", "SKKeyframeSequence8.m"),
}
local MAIN = path.join(TESTS, "SpriteKit", "keyframes_main.m")

local function clang()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--find", "clang"}):trim()
end

local function macos_sdk()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
end

local function build(work, name, sources, extra)
    local output = path.join(work, name)
    local flags = {"-O1", "-fobjc-arc", "-w", "-isysroot", macos_sdk(), "-framework", "Foundation", "-framework", "AppKit", "-framework", "CoreGraphics", "-framework", "SpriteKit"}
    os.vrunv(clang(), table.join(flags, extra or {}, sources, {"-o", output}))
    return output
end

local function run(program, arguments)
    return os.iorunv(program, arguments or {})
end

local function lines_of(text)
    local lines = {}
    for line in string.gmatch(text, "([^\n]*)\n") do
        table.insert(lines, line)
    end
    return lines
end

local function compare(label, expected, actual)
    local differing = {}
    for index, line in ipairs(expected) do
        if actual[index] ~= line then
            table.insert(differing, string.format("line %d\n    macOS:    %s\n    backport: %s", index, line, tostring(actual[index])))
        end
    end
    assert(#actual == #expected and #differing == 0, label .. " differ from the SpriteKit framework:\n  " .. table.concat(differing, "\n  "))
end

function main()
    local work = workspace.fresh("spritekit-keyframes")

    local oracle_program = build(work, "oracle_keyframes", {MAIN}, {})
    local oracle = lines_of(run(oracle_program))
    assert(#oracle > 0, "the macOS keyframe lines printed nothing")

    local sources = {MAIN}
    for _, source in ipairs(SOURCES) do
        table.insert(sources, source)
    end
    local backport_program = build(work, "backport_keyframes", sources, {"-DREVENANT_HOST_BUILD"})
    compare("the keyframe sequences", oracle, lines_of(run(backport_program)))

    local archive = path.join(work, "keyframes.archive")
    run(oracle_program, {"write", archive})
    local apple_read = lines_of(run(oracle_program, {"read", archive}))
    assert(#apple_read > 0, "the macOS framework read no archive")
    compare("the archived keyframe sequence", apple_read, lines_of(run(backport_program, {"read", archive})))

    os.tryrm(work)
    print(string.format("SPRITEKIT_KEYFRAMES_TEST passed (%d lines agree with the SpriteKit framework, archive read back)", #oracle))
end
