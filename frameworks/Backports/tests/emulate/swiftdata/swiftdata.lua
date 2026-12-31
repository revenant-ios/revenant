local layout = import("revenant.apple.device_layout", {anonymous = true})
local runs = import("revenant.emulate_runs", {anonymous = true})
local PROGRAM = "emulateswiftdata"

local function sample_lines(file, expected)
    local wanted, kept = {}, {}
    for _, line in ipairs(expected) do
        wanted[line:split(":", {plain = true})[1]] = true
    end
    for _, line in ipairs(runs.lines(file)) do
        if wanted[line:split(":", {plain = true})[1]] then
            table.insert(kept, line)
        end
    end
    return kept
end

function main(firmware)
    local sample = path.join(os.scriptdir(), "..", "..", "SwiftDataMacros")
    local sources = {path.join(sample, "main.swift"), path.join(sample, "Model.swift")}
    local out, xmake = runs.install("swiftdata", path.join(os.scriptdir(), "..", "..", "..", "..", ".."),
                                    table.join(os.files(path.join(os.scriptdir(), "*")), sources), firmware)
    local run = path.join(out, "run.log")
    local ran = xmake({"emulate", "-s", "120", "-t", "600", "run", path.join(layout.libexec(), PROGRAM)}, run, {try = true})

    local host = path.join(out, "host")
    os.vrunv("xcrun", table.join({"swiftc", "-O", "-o", host}, sources))
    os.execv(host, {}, {stdout = host .. ".out"})

    local lines = runs.lines(host .. ".out")
    local expected, got = table.concat(lines, "\n"), table.concat(sample_lines(run, lines), "\n")
    assert(expected:endswith("swiftdata end"), "the sample did not finish with the frameworks of the Mac")
    assert(ran == 0, "the emulated run exited " .. ran .. ", see " .. run)
    assert(expected == got, "SwiftData in the guest differs from the Mac's in " .. out .. ":\n" .. expected .. "\n---\n" .. got)
end
