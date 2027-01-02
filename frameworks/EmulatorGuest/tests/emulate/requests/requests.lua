local runs = import("revenant.emulate_runs", {anonymous = true})

local DRIVER = "org.revenant.emulaterequests"
local MINIMUM = {["6.1.3+iPhone4.1"] = "6.1.3", ["6.0+iPod4.1"] = "6.0"}

function main(firmware)
    local minimum = MINIMUM[firmware or "6.1.3+iPhone4.1"]
    if not minimum then
        raise("the requests case runs on 6.1.3+iPhone4.1 or 6.0+iPod4.1, not %s", firmware)
    end
    os.setenv("REVENANT_REQUESTS_MINIMUM", minimum)
    local out, xmake = runs.prepare("requests", path.join(os.scriptdir(), "..", "..", "..", "..", ".."),
                                    os.files(path.join(os.scriptdir(), "*")), nil)
    local log = path.join(out, "launch.log")
    local ran = xmake({"emulate", "-s", "1500", "-t", "3600", "launch", DRIVER, "until-exit"}, log, {try = true})
    local passed = false
    for _, line in ipairs(runs.lines(log)) do
        if line:startswith("REQUESTS-") then
            print(line)
        end
        if line == "REQUESTS-PASS" then
            passed = true
        end
    end
    if not passed then
        print("the requests did not all pass (the launch returned " .. ran .. "); the log is " .. log)
        os.exit(1)
    end
    print("the requests answered as the installer promises, and the driver exited " .. ran)
    os.exit(0)
end
