local workspace = import("revenant.workspace", {anonymous = true})
local backports = path.absolute(path.join(os.scriptdir(), ".."))

local HEADER = "-----BEGIN PRIVATE KEY-----"
local FOOTER = "-----END PRIVATE KEY-----"

local function scalar_of(file)
    local text = os.iorunv("openssl", {"pkey", "-in", file, "-text", "-noout"})
    local block = text:match("priv:%s*\n(.-)\npub:")
    assert(block, "openssl printed no private key for " .. file)
    local bytes = {}
    for pair in block:gmatch("%x%x") do
        table.insert(bytes, pair)
    end
    if #bytes == 33 and bytes[1] == "00" then
        table.remove(bytes, 1)
    end
    assert(#bytes == 32, string.format("openssl printed %d key bytes for %s", #bytes, file))
    return table.concat(bytes):lower()
end

local function body_of(text)
    local lines = {}
    for line in text:gmatch("[^\n]+") do
        if not line:find("-----", 1, true) then
            table.insert(lines, line)
        end
    end
    return table.concat(lines)
end

local function pem(body)
    return HEADER .. "\n" .. body .. "\n" .. FOOTER .. "\n"
end

local function write(file, text)
    io.writefile(file, text)
end

function main()
    local out = workspace.run("backports-tests", "CloudKitCredentials")
    local keys = path.join(out, "keys")
    os.tryrm(keys)
    os.mkdir(keys)

    local sec1 = path.join(keys, "sec1.pem")
    local standard = path.join(keys, "standard.p8")
    os.vrunv("openssl", {"ecparam", "-name", "prime256v1", "-genkey", "-noout", "-out", sec1})
    os.vrunv("openssl", {"pkcs8", "-topk8", "-nocrypt", "-in", sec1, "-out", standard})

    local text = io.readfile(standard)
    local body = body_of(text)
    write(path.join(keys, "crlf.p8"), (text:gsub("\n", "\r\n")))
    write(path.join(keys, "preamble.p8"), "Apple Developer key file\n" .. text)
    write(path.join(keys, "truncated.p8"), pem(body:sub(1, 4 * math.floor(#body / 8))))
    write(path.join(keys, "no-footer.p8"), HEADER .. "\n" .. body .. "\n")
    write(path.join(keys, "empty.p8"), "")

    local wrong = path.join(keys, "wrong-length.der")
    io.writefile(wrong, string.char(0x30, 0x84, 0x7f, 0xff, 0xff, 0xff, 0x02, 0x01, 0x00))
    local wrong_base64 = path.join(keys, "wrong-length.b64")
    os.vrunv("openssl", {"base64", "-in", wrong, "-out", wrong_base64})
    write(path.join(keys, "wrong-length.p8"), pem(body_of(io.readfile(wrong_base64))))

    local flags = {"-fobjc-arc", "-w", "-g", "-O1", "-fsanitize=address", "-mmacosx-version-min=10.15",
        "-DREVENANT_GATEWAY", "-D__IPHONE_OS_VERSION_MAX_ALLOWED=260000", "-DREVENANT_CANDIDATE",
        "-I", path.join(backports, "src", "CloudKit"), "-I", path.join(backports, "src")}
    local objects = {}
    for _, source in ipairs(os.files(path.join(backports, "src", "CloudKit", "*.m"))) do
        local object = path.join(out, path.basename(source) .. ".o")
        os.vrunv("xcrun", table.join({"clang", "-c"}, flags, {"-o", object, source}))
        table.insert(objects, object)
    end
    local guard = path.join(out, "sign_guard.o")
    os.vrunv("xcrun", {"clang", "-c", "-w", "-g", "-fsanitize=address", "-o", guard, path.join(backports, "tests", "CloudKit", "sign_guard.c")})
    table.insert(objects, guard)
    local test = path.join(out, "credentials.o")
    os.vrunv("xcrun", table.join({"clang", "-c"}, flags, {"-o", test, path.join(backports, "tests", "CloudKit", "credentials.m")}))
    table.insert(objects, test)
    local binary = path.join(out, "credentials")
    os.vrunv("xcrun", table.join({"clang", "-fobjc-arc", "-g", "-fsanitize=address", "-o", binary}, objects,
        {"-framework", "Foundation", "-framework", "CoreLocation", "-framework", "Security", "-lz"}))

    local run = os.iorunv(binary, {keys})
    local checks, failures = run:match("CREDENTIALS checks=(%d+) failures=(%d+)")
    assert(checks, "the credentials run printed no summary")
    local failed = {}
    for line in run:gmatch("[^\n]+") do
        if line:find("^FAIL ") then
            table.insert(failed, line)
        end
    end
    assert(tonumber(failures) == 0 and #failed == 0, string.format("%d credential checks fail:\n%s", #failed, table.concat(failed, "\n")))
    assert(tonumber(checks) >= 12, string.format("the credentials run made %s checks, fewer than declared", checks))

    local scalars = {}
    for name, hex in run:gmatch("SCALAR (%S+) (%x+)") do
        scalars[name] = hex
    end
    local expected = scalar_of(standard)
    assert(scalars["standard.p8"] == expected, "the PKCS#8 scalar differs from openssl's")
    assert(scalars["crlf.p8"] == expected, "the CRLF scalar differs from openssl's")
    assert(scalars["preamble.p8"] == expected, "the preamble scalar differs from openssl's")
    assert(scalars["sec1.pem"] == scalar_of(sec1), "the SEC1 scalar differs from openssl's")
    print(string.format("CloudKit credentials: %s checks pass; 4 key forms give openssl's scalar, 4 malformed keys are refused under AddressSanitizer", checks))
end
