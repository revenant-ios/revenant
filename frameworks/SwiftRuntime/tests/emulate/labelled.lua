local layout = import("revenant.apple.device_layout", {anonymous = true})
local runs = import("revenant.emulate_runs", {anonymous = true})

function run(case, expected, firmware)
    local out, xmake = runs.install(case, path.join(os.scriptdir(), "..", "..", "..", ".."),
                                    os.files(path.join(os.scriptdir(), case, "*")), firmware)
    local run = path.join(out, "run.log")
    local ran = xmake({"emulate", "-s", "240", "-t", "1500", "run", path.join(layout.libexec(), "emulate" .. case)},
                      run, {try = true})
    local seen = {}
    local failures = {}
    local finished = false
    for _, line in ipairs(runs.lines(run)) do
        if line:startswith(case .. ":") then
            print(line)
            local label, verdict = line:match("^%w+: (%S+)%s*(%S*)")
            if label == "done" then
                finished = true
            elseif verdict == "OK" then
                seen[label] = true
            else
                table.insert(failures, line)
            end
        end
    end
    for _, label in ipairs(expected) do
        if not seen[label] then
            table.insert(failures, case .. ": " .. label .. " did not print OK, see " .. run)
        end
    end
    if not finished then
        table.insert(failures, case .. ": the program did not reach its last line, see " .. run)
    end
    if ran ~= 0 then
        table.insert(failures, "the run itself exited " .. ran)
    end
    for _, line in ipairs(failures) do
        print(line)
    end
    os.exit(#failures == 0 and 0 or 1)
end
