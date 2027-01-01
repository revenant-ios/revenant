local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local SOURCE = path.join(BACKPORTS, "src", "MultipeerConnectivity", "MCPeerID.m")
local MAIN = path.join(TESTS, "MultipeerConnectivity", "peer_id_main.m")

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
    local work = workspace.fresh("multipeer-peer-id")

    local oracle = lines_of(run(build(work, "oracle_peer", {MAIN}, {"-framework", "MultipeerConnectivity"})))
    assert(#oracle > 0, "the macOS MCPeerID printed nothing")

    local backport = lines_of(run(build(work, "backport_peer", {MAIN, SOURCE}, {"-DREVENANT_HOST_BUILD"})))

    local differing = {}
    for index, line in ipairs(oracle) do
        if backport[index] ~= line then
            table.insert(differing, string.format("line %d\n    macOS:    %s\n    backport: %s", index, line, tostring(backport[index])))
        end
    end
    assert(#backport == #oracle and #differing == 0, "MCPeerID differs from the MultipeerConnectivity framework:\n  " .. table.concat(differing, "\n  "))

    os.tryrm(work)
    print(string.format("MULTIPEER_PEER_ID_TEST passed (%d lines agree with the MultipeerConnectivity framework)", #oracle))
end
