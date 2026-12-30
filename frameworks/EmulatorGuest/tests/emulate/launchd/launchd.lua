local layout = import("revenant.apple.device_layout", {anonymous = true})
local runs = import("revenant.emulate_runs", {anonymous = true})

local PROGRAM = "emulatelaunchd"

function main(firmware)
    local out, xmake = runs.install("launchd", path.join(os.scriptdir(), "..", "..", "..", "..", ".."),
                                    os.files(path.join(os.scriptdir(), "*")), firmware)
    local run = path.join(out, "run.log")
    local ran = xmake({"emulate", "-s", "240", "-t", "1500", "run", path.join(layout.libexec(), PROGRAM)},
                      run, {try = true})
    local probes = {}
    for _, line in ipairs(runs.lines(run)) do
        if line:startswith("probe:") then
            table.insert(probes, line)
        end
    end
    for _, line in ipairs(probes) do
        print(line)
    end
    if #probes == 0 then
        print("the run printed no probe line: the program did not run, see " .. run)
    end
    print("the run itself exited " .. ran)
    os.exit(ran)
end
