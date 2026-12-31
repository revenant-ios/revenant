local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local SOURCES = {
    path.join(BACKPORTS, "src", "NetworkExtension", "NEOnDemandRule.m"),
    path.join(BACKPORTS, "src", "NetworkExtension", "NEVPNProtocol.m"),
    path.join(BACKPORTS, "src", "NetworkExtension", "NEProxySettings.m"),
    path.join(BACKPORTS, "src", "SpriteKit", "SKRegion8.m"),
}
local MAIN = path.join(TESTS, "NetworkExtension", "secure_collections_main.m")

local function clang()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--find", "clang"}):trim()
end

local function macos_sdk()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
end

local function build(work, name, sources, frameworks, extra)
    local output = path.join(work, name)
    local flags = {"-O1", "-fobjc-arc", "-w", "-isysroot", macos_sdk()}
    for _, framework in ipairs(frameworks) do
        table.insert(flags, "-framework")
        table.insert(flags, framework)
    end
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
    local work = workspace.fresh("secure-collections")

    local oracle = lines_of(run(build(work, "oracle_secure", {MAIN}, {"Foundation", "NetworkExtension", "SpriteKit", "CoreGraphics"})))
    assert(#oracle > 0, "the macOS secure-coding program printed nothing")

    local sources = {MAIN}
    for _, source in ipairs(SOURCES) do
        table.insert(sources, source)
    end
    local backport = lines_of(run(build(work, "backport_secure", sources, {"Foundation", "SpriteKit", "CoreGraphics"}, {"-DREVENANT_HOST_BUILD"})))

    local differing = {}
    for index, line in ipairs(oracle) do
        if backport[index] ~= line then
            table.insert(differing, string.format("line %d\n    macOS:    %s\n    backport: %s", index, line, tostring(backport[index])))
        end
    end
    assert(#backport == #oracle and #differing == 0, "the secure-coding round trips differ from the frameworks:\n  " .. table.concat(differing, "\n  "))

    os.tryrm(work)
    print(string.format("SECURE_COLLECTIONS_TEST passed (%d lines agree with the frameworks)", #oracle))
end
