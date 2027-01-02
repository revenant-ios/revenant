local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local SOURCES = path.join(BACKPORTS, "src", "AVFoundation")
local MAIN = path.join(TESTS, "AVFoundation", "legible_read_main.m")
local OUTPUT = path.join(SOURCES, "AVPlayerItemLegibleOutput7.m")
local LEGIBLE = {
    path.join(SOURCES, "AVPlayerItemLegibleCues7.m"),
    path.join(SOURCES, "AVPlayerItem+LegibleOutput7.m"),
    path.join(SOURCES, "RevenantVideoOutputItem.m"),
}

local function clang()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--find", "clang"}):trim()
end

local function macos_sdk()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
end

local function build(work, name, sources, flags_more)
    local program = path.join(work, name)
    local flags = {"-O1", "-fobjc-arc", "-w", "-isysroot", macos_sdk(), "-I", SOURCES, "-framework", "Foundation", "-framework", "AVFoundation",
                   "-framework", "CoreMedia", "-framework", "CoreVideo"}
    os.vrunv(clang(), table.join(flags, flags_more, sources, {"-o", program}))
    return program
end

local function cases(output)
    local found = {}
    for line in string.gmatch(output, "([^\n]*)\n") do
        if string.match(line, "^CASE ") then
            table.insert(found, line)
        end
    end
    return found
end

function main()
    local work = workspace.fresh("avfoundation-legible-read")
    local reference = cases(os.iorunv(build(work, "reference", {MAIN}, {}), {work}))
    local object = build(work, "output.o", {OUTPUT}, {"-c", "-DRevenantReadLegibleCues=RevenantTestReadLegibleCues"})
    local output = os.iorunv(build(work, "backport", table.join({MAIN, object}, LEGIBLE), {"-DREVENANT_BACKPORT"}), {work})
    local backport = cases(output)
    assert(table.concat(reference, "\n") == table.concat(backport, "\n"),
           "the backport's deliveries differ from macOS.\nmacOS:\n" .. table.concat(reference, "\n") .. "\nbackport:\n" .. table.concat(backport, "\n"))
    assert(table.concat(backport, "\n"):find("CASE read_fails_once_play_through 0.500 Cue", 1, true), "a failed read must be retried: " .. table.concat(backport, " | "))
    assert(table.concat(backport, "\n"):find("CASE late_read_select_inside_cue 0.500 Cue", 1, true), "a late read must deliver the cue active at the selection: " .. table.concat(backport, " | "))
    assert(output:find("SWITCH before the held read ends 1\n", 1, true), "a track selected while an older read runs must be read at once:\n" .. output)
    assert(output:find("SWITCH after the held read ends 1\n", 1, true), "the older read must not deliver again:\n" .. output)
    local reads = tonumber(output:match("UNREADABLE reads in five seconds (%d+)"))
    assert(reads and reads >= 3 and reads <= 4, "an unreadable track is retried after 0.5, 1, 2 and 4 seconds:\n" .. output)
    os.tryrm(work)
    print(string.format("AVFOUNDATION_LEGIBLE_READ_TEST passed (%d lines: a read that fails once is retried, a late read delivers the cue active at its selection, as macOS does)", #reference))
end
