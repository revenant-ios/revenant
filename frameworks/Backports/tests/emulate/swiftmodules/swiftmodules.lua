local layout = import("revenant.apple.device_layout", {anonymous = true})
local runs = import("revenant.emulate_runs", {anonymous = true})
local PROGRAM = "emulateswiftmodules"

local function module_lines(file)
    local kept = {}
    for _, line in ipairs(runs.lines(file)) do
        if line:startswith("module ") then
            table.insert(kept, line)
        end
    end
    return kept
end

function main(firmware)
    local out, xmake = runs.install("swiftmodules", path.join(os.scriptdir(), "..", "..", "..", "..", ".."),
                                    os.files(path.join(os.scriptdir(), "*")), firmware)
    local run = path.join(out, "run.log")
    local ran = xmake({"emulate", "-s", "120", "-t", "600", "run", path.join(layout.libexec(), PROGRAM)}, run, {try = true})

    local host = path.join(out, "host")
    os.vrunv("xcrun", {"swiftc", "-O", path.join(os.scriptdir(), "main.swift"), "-o", host})
    os.execv(host, {}, {stdout = host .. ".out"})

    local expected, got = table.concat(module_lines(host .. ".out"), "\n"), table.concat(module_lines(run), "\n")
    assert(expected:endswith("module end"), "the program did not finish with the frameworks of the Mac")
    assert(ran == 0, "the emulated run exited " .. ran .. ", see " .. run)
    assert(expected == got, "the modules in the guest differ from the Mac's frameworks in " .. out .. ":\n" .. expected .. "\n---\n" .. got)
end
