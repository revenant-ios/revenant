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
    local identity = import("Network.tls.identity", {rootdir = path.join(backports, "tests"), anonymous = true}).write_source(made)
    local program = path.join(backports, "tests", "Network", "tlsserver", "main.swift")

    local out, xmake = runs.install("networktls", path.join(os.scriptdir(), "..", "..", "..", "..", ".."),
                                    table.join(os.files(path.join(os.scriptdir(), "*")), identity, program), firmware)
    local run = path.join(out, "run.log")
    local ran = xmake({"emulate", "-s", "240", "-t", "600", "run", path.join(layout.libexec(), PROGRAM)}, run, {try = true})

    local host = path.join(out, "host")
    os.vrunv("xcrun", {"swiftc", "-O", program, identity, "-o", host})
    os.execv(host, {}, {stdout = host .. ".out"})

    local expected, got = tls_lines(host .. ".out"), tls_lines(run)
    assert(#expected > 0, "the host Network TLS program printed nothing")
    assert(ran == 0, "the emulated run exited " .. ran .. ", see " .. run)
    assert(table.concat(expected, "\n") == table.concat(got, "\n"),
           "the emulated Network TLS differs from the host in " .. out .. ":\n" .. table.concat(expected, "\n") .. "\n---\n" .. table.concat(got, "\n"))
end
