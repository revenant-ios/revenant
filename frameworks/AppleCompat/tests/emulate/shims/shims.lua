local layout = import("revenant.apple.device_layout", {anonymous = true})
local runs = import("revenant.emulate_runs", {anonymous = true})

local PROGRAMS = {"at-race", "named", "pinned-path"}
local GUEST_FOLDER = "/private/var/tmp/revenant-shims"

function main(firmware)
    local out, xmake = runs.install("shims", path.join(os.scriptdir(), "..", "..", "..", "..", ".."),
                                    os.files(path.join(os.scriptdir(), "*")), firmware)
    local failed = false
    for _, name in ipairs(PROGRAMS) do
        local log = path.join(out, name .. ".log")
        local ran = xmake({"emulate", "-s", "240", "-t", "1500", "run", path.join(layout.libexec(), name), GUEST_FOLDER}, log, {try = true})
        print("%s exited %d, see %s", name, ran, log)
        for _, line in ipairs(runs.lines(log)) do
            if line:startswith("FAIL") then
                print(line)
            end
        end
        failed = failed or ran ~= 0
    end
    os.exit(failed and 1 or 0)
end
