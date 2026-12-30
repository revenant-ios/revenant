local layout = import("revenant.apple.device_layout", {anonymous = true})
local runs = import("revenant.emulate_runs", {anonymous = true})

local PROGRAM = "pin-leak"
local DESCRIPTORS = "512"
local GUEST_FOLDER = "/private/var/tmp/revenant-pin-leak"

function main(firmware)
    local out = runs.install("pin-leak", path.join(os.scriptdir(), "..", "..", "..", "..", ".."),
                             os.files(path.join(os.scriptdir(), "*")), firmware)
    local run = path.join(out, "run.log")
    local ran = os.execv("/bin/sh", {"-c", 'ulimit -n "$0"; exec "$@"', DESCRIPTORS, os.programfile(), "emulate", "-P", ".",
                                     "-s", "300", "-t", "1500", "run", path.join(layout.libexec(), PROGRAM), GUEST_FOLDER},
                         {curdir = out, stdout = run, stderr = run, try = true})
    for _, line in ipairs(runs.lines(run)) do
        if line:startswith("FAIL") then
            print(line)
        end
    end
    print("the run exited " .. ran .. " with the emulate command under a host descriptor limit of " .. DESCRIPTORS .. ", see " .. run)
    os.exit(ran)
end
