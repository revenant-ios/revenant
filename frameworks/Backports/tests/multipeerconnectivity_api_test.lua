local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local MC = path.join(BACKPORTS, "src", "MultipeerConnectivity")
local TLS = path.join(BACKPORTS, "src", "TLS")
local MAIN = path.join(TESTS, "MultipeerConnectivity", "api_main.m")

local SOURCES = {
    path.join(MC, "MCPeerID.m"),
    path.join(MC, "RevenantMCWire.m"),
    path.join(MC, "RevenantMCConnection.m"),
    path.join(MC, "RevenantMCListener.m"),
    path.join(MC, "MCSession.m"),
    path.join(MC, "MCNearbyServiceAdvertiser.m"),
    path.join(MC, "MCNearbyServiceBrowser.m"),
}

local TLS_SOURCES = {
    path.join(TLS, "RevenantTLSEngine.m"),
    path.join(TLS, "SecProtocolOptions13_0.m"),
    path.join(TLS, "SecProtocolMetadata13_0.m"),
    path.join(TLS, "SecObjectWrappers12_0.m"),
    path.join(TLS, "SecObjectWrappersIdentity12_0.m"),
}

local function clang()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--find", "clang"}):trim()
end

local function macos_sdk()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
end

local function lines_of(text)
    local lines = {}
    for line in string.gmatch(text, "([^\n]*)\n") do
        table.insert(lines, line)
    end
    return lines
end

function main()
    local boringssl = os.getenv("REVENANT_BORINGSSL") or raise("REVENANT_BORINGSSL is unset; run this through xmake test")
    assert(os.isfile(path.join(boringssl, "include", "openssl", "err.h")), "the macOS BoringSSL install has no headers: " .. boringssl)
    local work = workspace.fresh("multipeer-api")
    local flags = {"-O1", "-fobjc-arc", "-w", "-isysroot", macos_sdk(), "-framework", "Foundation", "-framework", "Security"}

    local oracle_binary = path.join(work, "oracle_api")
    os.vrunv(clang(), table.join(flags, {"-framework", "MultipeerConnectivity", MAIN, "-o", oracle_binary}))
    local oracle = lines_of(os.iorunv(oracle_binary, {}))
    assert(#oracle > 0, "the macOS MultipeerConnectivity API program printed nothing")

    local objects = {}
    for _, file in ipairs(TLS_SOURCES) do
        local object = path.join(work, path.basename(file) .. ".o")
        os.vrunv(clang(), {"-c", "-O1", "-fobjc-arc", "-w", "-isysroot", macos_sdk(), "-I" .. path.join(boringssl, "include"), file, "-o", object})
        table.insert(objects, object)
    end
    local backport_binary = path.join(work, "backport_api")
    os.vrunv(clang(), table.join(flags, {"-DREVENANT_HOST_BUILD", "-I" .. path.join(boringssl, "include")}, {MAIN}, SOURCES, objects,
        {path.join(boringssl, "lib", "libssl.a"), path.join(boringssl, "lib", "libcrypto.a"), "-lc++", "-o", backport_binary}))
    local backport = lines_of(os.iorunv(backport_binary, {}))

    local differing = {}
    for index, line in ipairs(oracle) do
        if backport[index] ~= line then
            table.insert(differing, string.format("line %d\n    macOS:    %s\n    backport: %s", index, line, tostring(backport[index])))
        end
    end
    assert(#backport == #oracle and #differing == 0, "the MultipeerConnectivity API differs from the framework:\n  " .. table.concat(differing, "\n  "))

    os.tryrm(work)
    print(string.format("MULTIPEER_API_TEST passed (%d lines agree with the MultipeerConnectivity framework)", #oracle))
end
