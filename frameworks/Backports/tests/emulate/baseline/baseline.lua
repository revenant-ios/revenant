import("core.base.json")

local layout = import("revenant.apple.device_layout", {anonymous = true})
local runs = import("revenant.emulate_runs", {anonymous = true})

local PROGRAM = "emulatebaseline"
local PROJECT = "org.revenant.emulatebaseline"

local function line_of(text, prefix)
    for line in text:gmatch("[^\n]+") do
        if line:find(prefix, 1, true) == 1 then
            return line
        end
    end
end

function main(firmware)
    local out, xmake = runs.install("baseline", path.join(os.scriptdir(), "..", "..", "..", "..", ".."),
                                    os.files(path.join(os.scriptdir(), "*")), firmware)
    local log = path.join(out, "run.log")
    local verdict = path.join(runs.images_of(PROJECT)[1], "run", "verdict.json")
    local ran = xmake({"emulate", "-s", "60", "-t", "900", "run", layout.libexec() .. "/" .. PROGRAM}, log, {try = true})
    print("the run itself exited " .. tostring(ran))
    if not os.isfile(verdict) then
        print("the run wrote no verdict; the log is " .. log)
        os.exit(1)
    end
    local stdout = json.loadfile(verdict).stdout or ""
    local text = stdout ~= "" and io.readfile(stdout) or ""
    local plain = line_of(text, "BASELINE-PROBE plain ")
    local raised = line_of(text, "BASELINE-PROBE raised ")
    local shift = line_of(text, "BASELINE-PROBE shift=")
    local done = line_of(text, "BASELINE-PROBE-DONE")
    for _, value in ipairs({plain or "", raised or "", shift or "", done or ""}) do
        if value ~= "" then
            print(value)
        end
    end
    for line in text:gmatch("[^\n]+") do
        if line:find("BASELINE-PROBE ct-", 1, true) == 1 or line:find("BASELINE-PROBE draw-in-rect", 1, true) == 1
            or line:find("BASELINE-PROBE draw-flipped", 1, true) == 1 or line:find("BASELINE-PROBE bounds", 1, true) == 1 then
            print(line)
        end
    end
    if not done or not plain or not raised or not shift then
        print("the probe did not finish its measurements; its stdout is " .. stdout)
        os.exit(1)
    end
    os.exit(0)
end
