local layout = import("revenant.apple.device_layout", {anonymous = true})
local runs = import("revenant.emulate_runs", {anonymous = true})
local workspace = import("revenant.workspace", {anonymous = true})
local backports = path.absolute(path.join(os.scriptdir(), "..", "..", ".."))
local PROGRAM = "emulatenetworktls"

local function tls_lines(file)
    local kept = {}
    for _, line in ipairs(runs.lines(file)) do
        if line:startswith("tls ") then
            table.insert(kept, line)
        end
    end
    return kept
end

function main(firmware)
    local made = workspace.run("emulate-networktls-identity")
    local identity = import("Network.tls.identity", {rootdir = path.join(backports, "tests"), anonymous = true}).write(made)
    local bytes = io.readfile(identity, {encoding = "binary"})
    local values = {}
    for index = 1, #bytes do
        table.insert(values, tostring(bytes:byte(index)))
    end
    local source = path.join(made, "identity.swift")
    io.writefile(source, string.format("let identityBytes: [UInt8] = [%s]\n", table.concat(values, ",")))

    local out, xmake = runs.install("networktls", path.join(os.scriptdir(), "..", "..", "..", "..", ".."),
                                    table.join(os.files(path.join(os.scriptdir(), "*")), source), firmware)
    local run = path.join(out, "run.log")
    local ran = xmake({"emulate", "-n", "host", "-s", "240", "-t", "1500", "run", path.join(layout.libexec(), PROGRAM)},
                      run, {try = true})
    for _, line in ipairs(runs.lines(run)) do
        if line:startswith("reach ") then
            print(line)
        end
    end

    local host = path.join(out, "host")
    os.vrunv("xcrun", {"swiftc", "-O", path.join(backports, "tests", "Network", "tlsserver", "main.swift"), "-o", host})
    os.execv(host, {identity}, {stdout = host .. ".out"})

    local function without_versions(lines)
        local kept = {}
        for _, line in ipairs(lines) do
            if not line:find(" version ", 1, true) then
                table.insert(kept, line)
            end
        end
        return kept
    end
    local expected, got = tls_lines(host .. ".out"), tls_lines(run)
    assert(#expected > 0, "the host Network TLS program printed nothing")
    assert(ran == 0, "the emulated run exited " .. ran .. ", see " .. run)
    assert(table.concat(without_versions(expected), "\n") == table.concat(without_versions(got), "\n"),
           "the emulated Network TLS differs from the host in " .. out .. ": host " .. #expected .. " lines, guest " .. #got)
    for _, line in ipairs(got) do
        if line:find(" version ", 1, true) then
            assert(line:find(" version 303", 1, true), "the iOS server must negotiate TLS 1.2, got: " .. line)
        end
    end
end
