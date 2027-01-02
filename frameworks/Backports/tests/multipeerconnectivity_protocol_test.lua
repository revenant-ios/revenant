local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local MC = path.join(BACKPORTS, "src", "MultipeerConnectivity")
local TLS = path.join(BACKPORTS, "src", "TLS")
local MAIN = path.join(TESTS, "MultipeerConnectivity", "protocol_main.m")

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

local MODES = {
    "connection",
    "lifetime",
    "descriptors",
    "disconnect",
    "frames",
    "admission",
    "mesh",
    "resource-names",
    "resource-interrupted",
    "resource-progress",
    "streams",
    "large",
    "resource-refused",
    "vanished",
    "found-once",
}

local function clang()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--find", "clang"}):trim()
end

local function macos_sdk()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
end

local function sanitizer_flags()
    local sanitizer = os.getenv("REVENANT_SANITIZER")
    if sanitizer == nil or sanitizer == "" then
        return {}
    end
    assert(sanitizer == "address" or sanitizer == "thread", "REVENANT_SANITIZER is address or thread")
    return {"-fsanitize=" .. sanitizer, "-g", "-fno-omit-frame-pointer"}
end

function main()
    local boringssl = os.getenv("REVENANT_BORINGSSL") or raise("REVENANT_BORINGSSL is unset; run this through xmake test")
    local work = workspace.fresh("multipeer-protocol")
    local sanitize = sanitizer_flags()
    local base = table.join({"-O1", "-fobjc-arc", "-w", "-isysroot", macos_sdk()}, sanitize)
    local frameworks = {"-framework", "Foundation", "-framework", "Security", "-framework", "MultipeerConnectivity"}
    local objects = {}
    for _, file in ipairs(TLS_SOURCES) do
        local object = path.join(work, path.basename(file) .. ".o")
        os.vrunv(clang(), table.join(base, {"-c", "-I" .. path.join(boringssl, "include"), file, "-o", object}))
        table.insert(objects, object)
    end
    local binary = path.join(work, "protocol")
    os.vrunv(clang(), table.join(base, frameworks, {"-DREVENANT_HOST_BUILD", "-I" .. path.join(boringssl, "include")}, {MAIN}, SOURCES, objects,
        {path.join(boringssl, "lib", "libssl.a"), path.join(boringssl, "lib", "libcrypto.a"), "-lc++", "-o", binary}))

    for _, mode in ipairs(MODES) do
        local log = path.join(work, mode .. ".log")
        local code = os.execv(binary, {mode}, {try = true, stdout = log, stderr = log})
        if code ~= 0 then
            local text = io.readfile(log)
            raise("multipeer protocol mode '" .. mode .. "' failed with status " .. tostring(code) .. ":\n" .. text)
        end
        print(io.readfile(log))
    end

    os.tryrm(work)
    print("MULTIPEER_PROTOCOL_TEST passed (" .. table.concat(MODES, ", ") .. ")")
end
