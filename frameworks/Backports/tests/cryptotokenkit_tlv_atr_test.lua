local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local MAIN = path.join(TESTS, "CryptoTokenKit", "tlv_atr_main.m")
local SOURCE = path.join(BACKPORTS, "src", "CryptoTokenKit", "CryptoTokenKit10.m")

local function clang()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--find", "clang"}):trim()
end

local function macos_sdk()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
end

local function build(work, name, sources, extra)
    local output = path.join(work, name)
    local flags = {"-O1", "-fobjc-arc", "-w", "-isysroot", macos_sdk(), "-I", path.join(TESTS, "CryptoTokenKit"), "-framework", "Foundation"}
    os.vrunv(clang(), table.join(flags, extra or {}, sources, {"-o", output}))
    return output
end

local function lines_of(text)
    local lines = {}
    for line in string.gmatch(text, "([^\n]*)\n") do
        table.insert(lines, line)
    end
    return lines
end

function main()
    local work = workspace.fresh("cryptotokenkit-tlv-atr")
    local oracle = lines_of(os.iorunv(build(work, "oracle_tlv", {MAIN}, {"-framework", "CryptoTokenKit"}), {}))
    assert(#oracle > 0, "the macOS TLV and ATR run printed nothing")
    local backport = lines_of(os.iorunv(build(work, "backport_tlv", {MAIN, SOURCE}, {"-DREVENANT_HOST_BUILD", "-I", path.join(BACKPORTS, "src")}), {}))

    local differing = {}
    for index, line in ipairs(oracle) do
        if backport[index] ~= line then
            table.insert(differing, string.format("line %d\n    macOS:    %s\n    backport: %s", index, line, tostring(backport[index])))
        end
    end
    assert(#backport == #oracle and #differing == 0, "the TLV and ATR answers differ from the CryptoTokenKit framework:\n  " .. table.concat(differing, "\n  "))

    os.tryrm(work)
    print(string.format("CRYPTOTOKENKIT_TLV_ATR_TEST passed (%d lines agree with the CryptoTokenKit framework)", #oracle))
end
