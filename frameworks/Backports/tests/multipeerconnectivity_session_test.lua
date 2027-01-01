local workspace = import("revenant.workspace", {anonymous = true})
local identity_fixture = import("Network.tls.identity", {rootdir = path.absolute(os.scriptdir()), anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local MC = path.join(BACKPORTS, "src", "MultipeerConnectivity")
local TLS = path.join(BACKPORTS, "src", "TLS")
local MAIN = path.join(TESTS, "MultipeerConnectivity", "session_main.m")

local SOURCES = {
    path.join(MC, "MCPeerID.m"),
    path.join(MC, "RevenantMCWire.m"),
    path.join(MC, "RevenantMCConnection.m"),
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

local PLAIN_ADVERTISER = {
    "ready advertiser",
    "invitation sess-guest accept",
    "state sess-guest connecting",
    "certificate nil",
    "state sess-guest connected",
    "data ping",
    "data tick",
    "stream log streamed",
    "resource start resource.txt",
    "resource resource.txt resource-body",
    "state sess-guest notConnected",
    "invitation sess-guest decline",
    "invitation sess-guest silent",
    "end advertiser",
}

local PLAIN_BROWSER = {
    "found sess-host host",
    "state sess-host connecting",
    "certificate nil",
    "state sess-host connected",
    "data pong",
    "resource sent ok",
    "state sess-host notConnected",
    "state sess-host notConnected",
    "state sess-host notConnected",
    "end browser",
}

local SECURE_ADVERTISER = {
    "ready advertiser",
    "invitation sess-guest accept",
    "state sess-guest connecting",
    "certificate 0",
    "state sess-guest connected",
    "data ping",
    "state sess-guest notConnected",
    "end advertiser",
}

local SECURE_BROWSER = {
    "found sess-host host",
    "state sess-host connecting",
    "certificate 1",
    "state sess-host connected",
    "data pong",
    "state sess-host notConnected",
    "end browser",
}

local REJECTED_ADVERTISER = {
    "ready advertiser",
    "invitation sess-guest accept",
    "end advertiser",
}

local REJECTED_BROWSER = {
    "found sess-host host",
    "state sess-host connecting",
    "certificate 1",
    "state sess-host notConnected",
    "end browser",
}

local REFUSED_ADVERTISER = {
    "ready advertiser",
    "invitation sess-guest accept",
    "end advertiser",
}

local REFUSED_BROWSER = {
    "found sess-host host",
    "state sess-host notConnected",
    "end browser",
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

local function compare(name, expected, got)
    local differing = {}
    for index = 1, math.max(#expected, #got) do
        if expected[index] ~= got[index] then
            table.insert(differing, string.format("line %d\n    expected: %s\n    got:      %s", index, tostring(expected[index]), tostring(got[index])))
        end
    end
    assert(#differing == 0, name .. " differs:\n  " .. table.concat(differing, "\n  ") .. "\n  all lines:\n    " .. table.concat(got, "\n    "))
end

local function run_pair(binary, work, mode, identity, advertiser_name, browser_name)
    local advertiser_out = path.join(work, advertiser_name .. ".out")
    local browser_out = path.join(work, browser_name .. ".out")
    local script = string.format("'%s' advertise '%s' %s '%s' > '%s' 2>&1 & sleep 2; '%s' browse '%s' %s '%s' > '%s' 2>&1; wait",
        binary, work, mode, identity, advertiser_out, binary, work, mode, identity, browser_out)
    os.execv("sh", {"-c", script})
    return lines_of(io.readfile(advertiser_out)), lines_of(io.readfile(browser_out))
end

function main()
    local boringssl = os.getenv("REVENANT_BORINGSSL") or raise("REVENANT_BORINGSSL is unset; run this through xmake test")
    local work = workspace.fresh("multipeer-session")
    local identity = identity_fixture.write(work)
    local flags = {"-O1", "-fobjc-arc", "-w", "-isysroot", macos_sdk(), "-framework", "Foundation", "-framework", "Security", "-framework", "MultipeerConnectivity"}
    local objects = {}
    for _, file in ipairs(TLS_SOURCES) do
        local object = path.join(work, path.basename(file) .. ".o")
        os.vrunv(clang(), {"-c", "-O1", "-fobjc-arc", "-w", "-isysroot", macos_sdk(), "-I" .. path.join(boringssl, "include"), file, "-o", object})
        table.insert(objects, object)
    end
    local binary = path.join(work, "session")
    os.vrunv(clang(), table.join(flags, {"-DREVENANT_HOST_BUILD", "-I" .. path.join(boringssl, "include")}, {MAIN}, SOURCES, objects,
        {path.join(boringssl, "lib", "libssl.a"), path.join(boringssl, "lib", "libcrypto.a"), "-lc++", "-o", binary}))

    local advertiser, browser = run_pair(binary, work, "plain", "none", "plain-advertiser", "plain-browser")
    compare("the plain advertiser", PLAIN_ADVERTISER, advertiser)
    compare("the plain browser", PLAIN_BROWSER, browser)

    advertiser, browser = run_pair(binary, work, "secure", identity, "secure-advertiser", "secure-browser")
    compare("the secure advertiser", SECURE_ADVERTISER, advertiser)
    compare("the secure browser", SECURE_BROWSER, browser)

    advertiser, browser = run_pair(binary, work, "rejected", identity, "rejected-advertiser", "rejected-browser")
    compare("the rejected advertiser", REJECTED_ADVERTISER, advertiser)
    compare("the rejected browser", REJECTED_BROWSER, browser)

    advertiser, browser = run_pair(binary, work, "refused", "none", "refused-advertiser", "refused-browser")
    compare("the refused advertiser", REFUSED_ADVERTISER, advertiser)
    compare("the refused browser", REFUSED_BROWSER, browser)

    os.tryrm(work)
    print("MULTIPEER_SESSION_TEST passed (plain, encrypted, rejected and refused connections as expected)")
end
