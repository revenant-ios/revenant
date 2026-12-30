local aliases = import("host_alias", {rootdir = path.join(os.scriptdir(), "..", "tools"), anonymous = true})
local workspace = import("revenant.workspace", {anonymous = true})

local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local SRC = path.join(BACKPORTS, "src", "Compression")

local CODECS = {{name = "lzfse", variable = "REVENANT_LZFSE"}, {name = "lz4", variable = "REVENANT_LZ4"}, {name = "xz", variable = "REVENANT_XZ"}}

local function codec_flags()
    local flags = {}
    for _, codec in ipairs(CODECS) do
        local installed = assert(os.getenv(codec.variable), "the test runs with the " .. codec.name .. " package, as xmake test does")
        table.insert(flags, "-I" .. path.join(installed, "include"))
        table.join2(flags, os.files(path.join(installed, "lib", "*.a")))
    end
    return flags
end

local function clang()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--find", "clang"}):trim()
end

local function macos_sdk()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
end

local function shim(work)
    local include = path.join(work, "include")
    os.mkdir(path.join(include, "zlib"))
    os.cp(path.join(macos_sdk(), "usr", "include", "zlib.h"), path.join(include, "zlib", "zlib.h"))
    return include
end

local function build(work, name, sources, extra)
    local output = path.join(work, name)
    local flags = {"-O1", "-isysroot", macos_sdk(), "-Wno-deprecated-declarations"}
    os.vrunv(clang(), table.join(flags, extra, sources, {"-o", output}))
    return output
end

local function equal_files(a, b)
    return io.readfile(a, {encoding = "binary"}) == io.readfile(b, {encoding = "binary"})
end

local function runs(program, args)
    local ok = false
    try {
        function ()
            os.vrunv(program, args)
            ok = true
        end,
        catch {
            function () ok = false end
        }
    }
    return ok
end

local function deterministic_bytes(count, seed)
    local out, state = {}, seed
    for i = 1, count do
        state = (state * 1103515245 + 12345) % 2147483648
        out[i] = string.char((state >> 16) & 0xff)
    end
    return table.concat(out)
end

local function run()
    local work = workspace.fresh("compression-roundtrip")
    local backport = build(work, "backport_codec", {path.join(TESTS, "compression", "backport_codec.c"), path.join(SRC, "CompressionBuffer.c")},
                           table.join({"-I" .. shim(work)}, codec_flags(), aliases.flags({path.join(SRC, "CompressionBuffer.c")}), {"-lz"}))
    local oracle = build(work, "oracle_codec", {path.join(TESTS, "compression", "oracle_codec.c")}, {"-lcompression"})

    local mixed = (function ()
        local out = {}
        for i = 1, 20000 do out[i] = string.char((i * 2654435761) % 251) end
        return table.concat(out)
    end)()
    local inputs = {
        {name = "text", bytes = string.rep("The quick brown fox jumps over the lazy dog. ", 500)},
        {name = "zeros", bytes = string.rep("\0", 65536)},
        {name = "short", bytes = "a"},
        {name = "mixed", bytes = mixed},
        {name = "long", bytes = string.rep(mixed, 15)},
        {name = "random", bytes = deterministic_bytes(200000, 2463534242)},
    }
    local failures = {}
    local function check(name, got, want, what)
        if not equal_files(want, got) then
            table.insert(failures, name .. ": " .. what)
        end
    end
    for _, input in ipairs(inputs) do
        local raw = path.join(work, input.name .. ".raw")
        io.writefile(raw, input.bytes, {encoding = "binary"})
        local function out(suffix) return path.join(work, input.name .. "." .. suffix) end

        os.vrunv(backport, {"encode", raw, out("backport.lzfse")})
        os.vrunv(oracle, {"encode", raw, out("oracle.lzfse")})
        os.vrunv(oracle, {"decode", out("backport.lzfse"), out("oracle-of-backport.raw")})
        check(input.name, out("oracle-of-backport.raw"), raw, "the backport's buffer stream does not decode with macOS libcompression")
        os.vrunv(backport, {"decode", out("oracle.lzfse"), out("backport-of-oracle.raw")})
        check(input.name, out("backport-of-oracle.raw"), raw, "macOS libcompression's buffer stream does not decode with the backport")

        os.vrunv(backport, {"stream-encode", raw, out("backport.stream.lzfse")})
        os.vrunv(oracle, {"stream-decode", out("backport.stream.lzfse"), out("oracle-stream-of-backport.raw")})
        check(input.name, out("oracle-stream-of-backport.raw"), raw, "the backport's stream does not decode with macOS libcompression's stream API")
        os.vrunv(oracle, {"decode", out("backport.stream.lzfse"), out("oracle-buffer-of-backport-stream.raw")})
        check(input.name, out("oracle-buffer-of-backport-stream.raw"), raw, "the backport's stream does not decode as a buffer with macOS libcompression")

        os.vrunv(oracle, {"stream-encode", raw, out("oracle.stream.lzfse")})
        os.vrunv(backport, {"stream-decode", out("oracle.stream.lzfse"), out("backport-stream-of-oracle.raw")})
        check(input.name, out("backport-stream-of-oracle.raw"), raw, "macOS libcompression's stream does not decode with the backport's stream API")
    end

    local control = path.join(work, "corrupt.raw")
    local stream = io.readfile(path.join(work, "text.oracle.lzfse"), {encoding = "binary"})
    local middle = math.floor(#stream / 2)
    local damage = {}
    for at = middle, middle + 15 do
        table.insert(damage, string.char(stream:byte(at) ~ 0xff))
    end
    io.writefile(control, stream:sub(1, middle - 1) .. table.concat(damage) .. stream:sub(middle + 16), {encoding = "binary"})
    local damaged = path.join(work, "corrupt.decoded")
    local decoded = runs(backport, {"decode", control, damaged})
    if decoded and equal_files(path.join(work, "text.raw"), damaged) then
        table.insert(failures, "negative control: a damaged stream decoded to the original, so the comparison proves nothing")
    end

    assert(#failures == 0, "the Compression backport and macOS libcompression disagree:\n  " .. table.concat(failures, "\n  "))
    os.tryrm(work)
    print("COMPRESSION_ROUNDTRIP_TEST passed")
end

function main()
    run()
end
