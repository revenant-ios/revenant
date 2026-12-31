local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local OUTPUT = path.join(BACKPORTS, "src", "Photos", "PHContentEditingOutput.m")
local ADJUSTMENT = path.join(BACKPORTS, "src", "Photos", "PHAdjustmentData.m")
local MAIN = path.join(TESTS, "Photos", "content_editing_output_main.m")

local function clang()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--find", "clang"}):trim()
end

local function macos_sdk()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
end

local function build(work, name, sources, extra)
    local output = path.join(work, name)
    local flags = {"-O1", "-fobjc-arc", "-w", "-isysroot", macos_sdk(), "-framework", "Foundation", "-framework", "Photos"}
    os.vrunv(clang(), table.join(flags, extra or {}, sources, {"-o", output}))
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
    local work = workspace.fresh("photos-content-editing-output")

    local oracle = lines_of(os.iorunv(build(work, "oracle_output", {MAIN}, {}), {}))
    assert(#oracle > 0, "the macOS content editing output printed nothing")

    local backport = lines_of(os.iorunv(build(work, "backport_output", {MAIN, OUTPUT, ADJUSTMENT}, {"-DREVENANT_HOST_BUILD"}), {}))

    local differing = {}
    for index, line in ipairs(oracle) do
        if backport[index] ~= line then
            table.insert(differing, string.format("line %d\n    macOS:    %s\n    backport: %s", index, line, tostring(backport[index])))
        end
    end
    assert(#backport == #oracle and #differing == 0, "PHContentEditingOutput differs from the Photos framework:\n  " .. table.concat(differing, "\n  "))

    os.tryrm(work)
    print(string.format("PHOTOS_CONTENT_EDITING_OUTPUT_TEST passed (%d lines agree with the Photos framework)", #oracle))
end
