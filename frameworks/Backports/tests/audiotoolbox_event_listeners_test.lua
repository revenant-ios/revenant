local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local MAIN = path.join(TESTS, "AudioToolbox", "event_listeners_main.m")
local SOURCE = path.join(BACKPORTS, "src", "AudioToolbox", "RevenantAUListeners.m")

local function clang()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--find", "clang"}):trim()
end

local function macos_sdk()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
end

local function build(work, name, sources)
    local output = path.join(work, name)
    local flags = {"-O1", "-fobjc-arc", "-w", "-isysroot", macos_sdk(), "-framework", "Foundation", "-framework", "AudioToolbox"}
    os.vrunv(clang(), table.join(flags, sources, {"-o", output}))
    return output
end

local function lines_of(text)
    local lines = {}
    for line in string.gmatch(text, "([^\n]*)\n") do
        table.insert(lines, line)
    end
    return lines
end

function main()
    local work = workspace.fresh("audiotoolbox-event-listeners")

    local oracle = lines_of(os.iorunv(build(work, "oracle_event_listeners", {MAIN}), {}))
    assert(#oracle > 40, "the macOS event listener run printed too few lines: " .. #oracle)

    local backport = lines_of(os.iorunv(build(work, "backport_event_listeners", {MAIN, SOURCE}), {}))

    local differing = {}
    for index, line in ipairs(oracle) do
        if backport[index] ~= line then
            table.insert(differing, string.format("line %d\n    macOS:    %s\n    backport: %s", index, line, tostring(backport[index])))
        end
    end
    assert(#backport == #oracle and #differing == 0, "the AUEventListener calls differ from the AudioToolbox framework:\n  " .. table.concat(differing, "\n  "))

    os.tryrm(work)
    print(string.format("AUDIOTOOLBOX_EVENT_LISTENERS_TEST passed (%d lines agree with the AudioToolbox framework)", #oracle))
end
