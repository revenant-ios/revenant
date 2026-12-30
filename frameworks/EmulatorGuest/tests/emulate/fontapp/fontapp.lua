local runs = import("revenant.emulate_runs", {anonymous = true})

local BUNDLE = "org.revenant.emulatefontapp"

function main(firmware)
    local out, xmake = runs.prepare("fontapp", path.join(os.scriptdir(), "..", "..", "..", "..", ".."),
                                    os.files(path.join(os.scriptdir(), "*")), firmware)
    local log = path.join(out, "launch.log")
    local ran = xmake({"emulate", "-s", "1500", "-t", "3600", "launch", BUNDLE, "until-exit"}, log, {try = true})
    local text = io.readfile(log)
    for line in text:gmatch("[^\n]+") do
        if line:find("FONT-APP", 1, true) then
            print(line)
        end
    end
    if ran ~= 0 or not text:find("FONT-APP-DONE", 1, true) then
        print("the app did not finish its font call with status 0 (the launch returned " .. tostring(ran) .. "); the log is " .. log)
        os.exit(1)
    end
    print("FONT-APP started and got its system font")
    os.exit(0)
end
