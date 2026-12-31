local aliases = import("host_alias", {rootdir = path.join(os.scriptdir(), "..", "tools"), anonymous = true})
local workspace = import("revenant.workspace", {anonymous = true})
local sources = path.absolute(path.join(os.scriptdir(), "..", "src"))
local program = path.join(os.scriptdir(), "Network", "connection", "main.m")
local FRAMEWORKS = {"-framework", "Foundation", "-framework", "Network", "-framework", "Security", "-framework", "CFNetwork", "-framework", "SystemConfiguration"}

local function clang(arguments)
    os.vrunv("xcrun", table.join({"clang", "-fobjc-arc", "-w"}, arguments))
end

local function backport(output)
    local boringssl = os.getenv("REVENANT_BORINGSSL") or raise("REVENANT_BORINGSSL is unset; run this through xmake test")
    local files = table.join(os.files(path.join(sources, "Network", "*.m")), os.files(path.join(sources, "Network", "*.c")),
                             os.files(path.join(sources, "TLS", "*.m")), path.join(sources, "Foundation", "NWPathMonitor.m"))
    clang(table.join(files, program, aliases.flags(files), "-I" .. sources, "-I" .. path.join(sources, "Foundation"), "-I" .. path.join(sources, "TLS"),
                     "-I" .. path.join(boringssl, "include"), path.join(boringssl, "lib", "libssl.a"), path.join(boringssl, "lib", "libcrypto.a"),
                     "-lc++", FRAMEWORKS, "-o", output))
end

function main()
    local out = workspace.run("backports-tests", "NetworkConnection")
    local apple, ours = path.join(out, "host"), path.join(out, "backport")
    clang(table.join(program, FRAMEWORKS, "-o", apple))
    backport(ours)
    os.execv(apple, {}, {stdout = apple .. ".out"})
    os.execv(ours, {}, {stdout = ours .. ".out"})
    local expected, got = io.readfile(apple .. ".out"), io.readfile(ours .. ".out")
    assert(#expected > 0, "the program printed nothing with Apple's library")
    if expected ~= got then
        os.execv("diff", {"-u", apple .. ".out", ours .. ".out"}, {try = true})
    end
    assert(expected == got, "a connection behaves differently from Apple's, see " .. out)
end
