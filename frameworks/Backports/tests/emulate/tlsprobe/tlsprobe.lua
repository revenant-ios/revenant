local layout = import("revenant.apple.device_layout", {anonymous = true})
local runs = import("revenant.emulate_runs", {anonymous = true})

local PROGRAM = "emulatetlsprobe"
local NO_GCM = {"0x009c", "0x009d", "0xc02b", "0xc02c", "0xc02f", "0xc030"}

function main(firmware)
    local out, xmake = runs.install("tlsprobe", path.join(os.scriptdir(), "..", "..", "..", "..", ".."),
                                    os.files(path.join(os.scriptdir(), "*")), firmware)
    local run = path.join(out, "run.log")
    local ran = xmake({"emulate", "-n", "host", "-s", "240", "-t", "1500", "run", path.join(layout.libexec(), PROGRAM)},
                      run, {try = true})
    local probes = {}
    for _, line in ipairs(runs.lines(run)) do
        if line:startswith("probe:") then
            table.insert(probes, line)
        end
    end
    assert(#probes > 0, "the run printed no probe line: the program did not run, see " .. run)
    assert(ran == 0, "the run exited " .. ran .. ", see " .. run)

    local text = table.concat(probes, "\n")
    assert(text:find("probe: version TLS1.2 set 0 max TLS1.2", 1, true), "the firmware does not stop at TLS 1.2")
    for _, cipher in ipairs(NO_GCM) do
        assert(not text:find("probe: cipher " .. cipher .. " ", 1, true), "the firmware offers the AES-GCM suite " .. cipher)
    end
    for _, line in ipairs(probes) do
        print(line)
    end
end
