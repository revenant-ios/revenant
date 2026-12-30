local aliases = import("host_alias", {rootdir = path.join(os.scriptdir(), "..", "tools"), anonymous = true})
local workspace = import("revenant.workspace", {anonymous = true})
local backports = path.absolute(path.join(os.scriptdir(), ".."))
local tls = path.join(backports, "src", "TLS")
local security = path.join(backports, "src", "Security")
local transport = path.join(security, "SecureTransport")
local fixture = path.join(backports, "tests", "Security", "securetransport", "main.c")
local identity_fixture = import("Network.tls.identity", {rootdir = path.join(backports, "tests"), anonymous = true})

local function answers(paused, version, suite, left, pauses, resumed)
    return table.join({
        "^strict untrusted handshake status %-9807$",
        "^state refused 0 1$",
        "^break on server auth status %-9841$",
        "^state paused 0 1$",
    }, paused, {
        "^anchored trust evaluation trusted$",
        "^second handshake status 0$",
        "^state connected 0 2$",
        "^protocols negotiated 0 http/1%.1$",
        "^negotiated protocol " .. version .. "$",
        "^negotiated cipher 0x" .. suite .. "$",
        "^client received pong$",
        "^buffered read size 0$",
        "^read after the server left %-" .. left .. "$",
        "^state left 0 4$",
        "^state closed 0 3$",
        "^rejecting break on server auth status %-9841$",
        "^rejected untrusted evaluation not trusted$",
        "^state fresh 0 0$",
        "^fresh buffered read size 0 0$",
        "^unset peer id 0 null 0$",
        "^empty peer id %-50$",
        "^peer id 0 abc$",
        "^requested peer name length 0 0$",
        "^requested peer name 0 0$",
        "^protocols unset %-50 none$",
        "^protocols offered %-50 none$",
        "^server settings 0 0 0$",
        "^datagram settings %-50 %-50 %-50 %-50$",
        "^server option 0 0 0 0 1$",
        "^server option 0 0 0 0 1$",
        "^close before the handshake 0$",
        "^state closed unused 0 3$",
        "^supported ciphers 0 0 same$",
        "^supported ciphers in no room %-9817$",
        "^enabled ciphers in no room %-9817$",
        "^ciphers at first 0 0 same$",
        "^choose ciphers 0$",
        "^ciphers chosen 0 0 same c02f 002f$",
        "^choose unknown ciphers %-50$",
        "^ciphers after unknown 0 0 same c02f 002f$",
        "^configuration 0 0 ecdhe 1 rsa 1 3des 1$",
        "^configuration 1 0 ecdhe 1 rsa 0 3des 0$",
        "^configuration 2 0 ecdhe 1 rsa 1 3des 0$",
        "^configuration 3 0 ecdhe 1 rsa 1 3des 0$",
        "^configuration 4 0 ecdhe 1 rsa 1 3des 1$",
        "^configuration 5 %-50 ecdhe 1 rsa 1 3des 1$",
        "^session tickets 0$",
        "^certificate before 0 0 names 0 %-1$",
        "^set certificate 0 %-9808 %-50 %-50$",
        "^set encryption certificate 0$",
        "^pauses" .. pauses .. "$",
        "^certificate asked 0 1 names 0 1 18 asked$",
        "^set while paused %-909 %-909 %-909 certificate 0$",
        "^certificate set 0 2 names 0 1 18 asked$",
        "^handshake with a certificate" .. resumed .. "$",
        "^certificate given 0 2 names 0 1 18 asked$",
        "^the server sees a chain of 1, ticket offered 0$",
        "^handshake with a certificate set before %-9841 0$",
        "^the server sees a chain of 2, ticket offered 1$",
        "^handshake without a certificate %-9841 0$",
        "^certificate not given 0 1 names 0 1 18 asked$",
        "^the server sees a chain of 0, ticket offered 0$",
        "^error set 0 0 write %-9806$",
        "^state in error 0 4$",
        "^client option status 0$",
        "^server context created$",
    })
end

local veneerPause = {"^write before server auth accepted status %-9800$"}
local veneerLines = answers(veneerPause, "10", "130[12]", "9816", " %-9841 %-9842", " 0")
local veneerCallbackLines = answers(veneerPause, "10", "130[12]", "9806", " %-9841 %-9842", " 0")
local systemLines = answers({}, "%d+", "%x+", "9806", " %-9842", " %-9841 0")

local callbackLines = {
    "^io callbacks read [1-9]%d* write [1-9]%d*$",
}

local variants = {
    {name = "veneer", probe = "RevenantAbsentSystemSymbol", veneer = true, lines = veneerLines},
    {name = "veneer-callbacks", probe = "RevenantAbsentSystemSymbol", io = true, veneer = true,
     lines = table.join(veneerCallbackLines, callbackLines)},
    {name = "system", io = true, lines = table.join(systemLines, callbackLines)},
}

local OPTION_SOURCES = {"SecProtocolOptions13_0.m", "SecProtocolMetadata13_0.m", "SecObjectWrappers12_0.m", "SecObjectWrappersIdentity12_0.m"}

local function clang(args)
    os.vrunv("xcrun", table.join({"clang"}, args))
end

function main()
    local out = workspace.run("backports-tests", "SecureTransport")
    local identity = identity_fixture.write(out)
    local boringssl = os.getenv("REVENANT_BORINGSSL") or raise("REVENANT_BORINGSSL is unset; run this through xmake test")
    assert(os.isfile(path.join(boringssl, "include", "openssl", "err.h")), "the macOS BoringSSL install has no headers: " .. boringssl)
    local include = {"-I" .. path.join(boringssl, "include")}
    local function compile(source, args, folder)
        local object = path.join(folder, path.basename(source) .. ".o")
        clang(table.join({"-c", "-Wno-deprecated-declarations"}, args, {source, "-o", object}))
        return object
    end
    local shared = {}
    table.insert(shared, compile(path.join(tls, "RevenantTLSEngine.m"), table.join({"-fobjc-arc"}, include), out))
    local sources = {path.join(transport, "RevenantSecureTransport.m")}
    for _, file in ipairs(OPTION_SOURCES) do
        table.insert(shared, compile(path.join(tls, file), {"-fobjc-arc"}, out))
        table.insert(sources, path.join(tls, file))
    end
    local renamed = aliases.flags(sources)
    local libraries = {path.join(boringssl, "lib", "libssl.a"), path.join(boringssl, "lib", "libcrypto.a"),
                       "-framework", "Foundation", "-framework", "Security", "-framework", "CoreFoundation", "-lc++"}
    for _, variant in ipairs(variants) do
        local folder = path.join(out, variant.name)
        os.mkdir(folder)
        local defines = variant.probe and {"-DREVENANT_SYSTEM_PROBE=\"" .. variant.probe .. "\""} or {}
        local object = compile(path.join(transport, "RevenantSecureTransport.m"), table.join({"-fobjc-arc"}, include, defines), folder)
        local fixtureDefines = {}
        if variant.io then
            table.insert(fixtureDefines, "-DREVENANT_FIXTURE_IO_FUNCS=1")
        end
        if variant.veneer then
            table.insert(fixtureDefines, "-DREVENANT_FIXTURE_VENEER=1")
        end
        local fixtureObject = compile(fixture, table.join(include, fixtureDefines), folder)
        local program = path.join(folder, "securetransport")
        clang(table.join(shared, {object, fixtureObject}, renamed, libraries, {"-o", program}))
        os.execv(program, {identity}, {stdout = program .. ".out"})
        local lines = {}
        for line in io.lines(program .. ".out") do
            table.insert(lines, line)
        end
        assert(#lines == #variant.lines, variant.name .. ": the SecureTransport program printed " .. #lines .. " lines, expected " .. #variant.lines)
        for index, pattern in ipairs(variant.lines) do
            assert(lines[index]:match(pattern), variant.name .. ": line " .. index .. " is '" .. lines[index] .. "', expected " .. pattern)
        end
    end
end
