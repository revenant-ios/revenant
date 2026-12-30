import("core.base.json")

local layout = import("revenant.apple.device_layout", {anonymous = true})
local runs = import("revenant.emulate_runs", {anonymous = true})

local PROJECT = "org.revenant.emulateoutput"
local KNOWN = "revenant-emulate-output"

function main(firmware)
    local out, xmake = runs.install("output", path.join(os.scriptdir(), "..", "..", "..", "..", ".."),
                                    os.files(path.join(os.scriptdir(), "*")), firmware)
    local verdict = path.join(runs.images_of(PROJECT)[1], "run", "verdict.json")
    local program = layout.libexec() .. "/emulateoutput"
    local cases = {
        {name = "end", seconds = "60", arguments = {}, stdout = {"stdout line 1"}},
        {name = "hang", seconds = "6", arguments = {"--hang"}, stdout = {"stdout line 1", "stdout line 2"}}
    }
    local failed = {}
    for _, case in ipairs(cases) do
        local log = path.join(out, case.name .. ".log")
        local filtered = path.join(out, case.name .. "-filtered.log")
        os.tryrm(verdict)
        local ran = xmake(table.join({"emulate", "-s", case.seconds, "run", program}, case.arguments), log, {try = true})
        print("%s: the run exited %d", case.name, ran)
        if not os.isfile(verdict) then
            table.insert(failed, case.name .. ": the run wrote no verdict; the log is " .. log)
        else
            local document = json.loadfile(verdict)
            xmake({"emulate", "log", KNOWN}, filtered, {try = true})
            local wanted = {{document.stderr, "stderr line 1", "the program's stderr"}, {filtered, "stdout line 1", "the output of xmake emulate log"}}
            for _, line in ipairs(case.stdout) do
                table.insert(wanted, {document.stdout, line, "the program's stdout"})
            end
            for _, item in ipairs(wanted) do
                if not runs.contains(item[1], KNOWN .. ": " .. item[2] .. " reached the host") then
                    table.insert(failed, string.format("%s: %s has no \"%s\"; the log is %s", case.name, item[3], item[2], log))
                end
            end
        end
    end
    for _, text in ipairs(failed) do
        print(text)
    end
    if #failed == 0 then
        print("what a program wrote reached the host, from a run that ends and from one that hangs")
    end
    os.exit(#failed == 0 and 0 or 1)
end
