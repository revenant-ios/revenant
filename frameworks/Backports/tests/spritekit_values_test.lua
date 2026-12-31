local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local SOURCES = {
    path.join(BACKPORTS, "src", "SpriteKit", "SKRange8.m"),
    path.join(BACKPORTS, "src", "SpriteKit", "SKConstraint8.m"),
    path.join(BACKPORTS, "src", "SpriteKit", "SKReachConstraints8.m"),
    path.join(BACKPORTS, "src", "SpriteKit", "SKRegion8.m"),
}
local MAIN = path.join(TESTS, "SpriteKit", "value_classes_main.m")

local function clang()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--find", "clang"}):trim()
end

local function macos_sdk()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
end

local function build(work, name, sources, extra)
    local output = path.join(work, name)
    local flags = {"-O1", "-fobjc-arc", "-w", "-isysroot", macos_sdk(), "-framework", "Foundation", "-framework", "CoreGraphics", "-framework", "SpriteKit"}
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

function main()
    local work = workspace.fresh("spritekit-values")

    local oracle = lines_of(run(build(work, "oracle_sprite", {MAIN}, {})))
    assert(#oracle > 0, "the macOS SpriteKit values printed nothing")

    local sources = {MAIN}
    for _, source in ipairs(SOURCES) do
        table.insert(sources, source)
    end
    local backport = lines_of(run(build(work, "backport_sprite", sources, {"-DREVENANT_HOST_BUILD"})))

    local differing = {}
    for index, line in ipairs(oracle) do
        if backport[index] ~= line then
            table.insert(differing, string.format("line %d\n    macOS:    %s\n    backport: %s", index, line, tostring(backport[index])))
        end
    end
    assert(#backport == #oracle and #differing == 0, "the SpriteKit values differ from the SpriteKit framework:\n  " .. table.concat(differing, "\n  "))

    os.tryrm(work)
    print(string.format("SPRITEKIT_VALUES_TEST passed (%d lines agree with the SpriteKit framework)", #oracle))
end
