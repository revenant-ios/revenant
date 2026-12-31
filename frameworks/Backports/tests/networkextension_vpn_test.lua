local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local SOURCES = {
    path.join(BACKPORTS, "src", "NetworkExtension", "NEVPNProtocol.m"),
    path.join(BACKPORTS, "src", "NetworkExtension", "NEProxySettings.m"),
}
local MAIN = path.join(TESTS, "NetworkExtension", "vpn_protocol_main.m")

local function clang()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--find", "clang"}):trim()
end

local function macos_sdk()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
end

local function build(work, name, sources, extra)
    local output = path.join(work, name)
    local flags = {"-O1", "-fobjc-arc", "-w", "-isysroot", macos_sdk(), "-framework", "Foundation"}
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
    local work = workspace.fresh("networkextension-vpn")

    local oracle = lines_of(run(build(work, "oracle_vpn", {MAIN}, {"-framework", "NetworkExtension"})))
    assert(#oracle > 0, "the macOS VPN protocols printed nothing")

    local sources = {MAIN}
    for _, source in ipairs(SOURCES) do
        table.insert(sources, source)
    end
    local backport = lines_of(run(build(work, "backport_vpn", sources, {"-DREVENANT_HOST_BUILD"})))

    local differing = {}
    for index, line in ipairs(oracle) do
        if backport[index] ~= line then
            table.insert(differing, string.format("line %d\n    macOS:    %s\n    backport: %s", index, line, tostring(backport[index])))
        end
    end
    assert(#backport == #oracle and #differing == 0, "the VPN protocols differ from the NetworkExtension framework:\n  " .. table.concat(differing, "\n  "))

    os.tryrm(work)
    print(string.format("NETWORKEXTENSION_VPN_TEST passed (%d lines agree with the NetworkExtension framework)", #oracle))
end
