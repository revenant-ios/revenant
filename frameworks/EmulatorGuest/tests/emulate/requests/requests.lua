local runs = import("revenant.emulate_runs", {anonymous = true})

local DRIVER = "org.revenant.emulaterequests"

function main(firmware)
    local out, xmake = runs.prepare("requests", path.join(os.scriptdir(), "..", "..", "..", "..", ".."),
                                    os.files(path.join(os.scriptdir(), "*")), firmware)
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
