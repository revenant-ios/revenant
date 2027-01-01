local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local MAIN = path.join(TESTS, "AudioToolbox", "listeners_race_main.m")
local SOURCE = path.join(BACKPORTS, "src", "AudioToolbox", "RevenantAUListeners.m")

local function clang()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--find", "clang"}):trim()
end

local function macos_sdk()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
end

function main()
    local work = workspace.fresh("audiotoolbox-listeners-race")
    local program = path.join(work, "race")
    os.vrunv(clang(), {"-O1", "-g", "-fsanitize=thread", "-fobjc-arc", "-w", "-isysroot", macos_sdk(), "-framework", "Foundation",
        "-framework", "AudioToolbox", MAIN, SOURCE, "-o", program})
    local text = os.iorunv(program, {})
    assert(text:find("race run finished", 1, true), "the race run did not finish")
    os.tryrm(work)
    print("AUDIOTOOLBOX_LISTENERS_RACE_TEST passed (ThreadSanitizer reports no data race between AUParameterSet and the listener calls)")
end
