local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local SOURCE = path.join(BACKPORTS, "src", "AVFoundation", "AVAssetResourceLoadingContentInformationRequest7.m")
local MAIN = path.join(TESTS, "AVFoundation", "content_information_main.m")

local function clang()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--find", "clang"}):trim()
end

local function macos_sdk()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
end

local function build(work, name, sources, extra)
    local output = path.join(work, name)
    local flags = {"-O1", "-fobjc-arc", "-w", "-isysroot", macos_sdk(), "-framework", "Foundation"}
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
    local work = workspace.fresh("avfoundation-content-information")

    local oracle = lines_of(os.iorunv(build(work, "oracle_content_information", {MAIN}, {"-framework", "AVFoundation"}), {}))
    assert(#oracle > 0 and oracle[#oracle] == "ok", "the macOS content information request did not run to the end")

    local backport = lines_of(os.iorunv(build(work, "backport_content_information", {MAIN, SOURCE}), {}))

    local differing = {}
    for index, line in ipairs(oracle) do
        if backport[index] ~= line then
            table.insert(differing, string.format("line %d\n    macOS:    %s\n    backport: %s", index, line, tostring(backport[index])))
        end
    end
    assert(#backport == #oracle and #differing == 0, "the content information request differs from the AVFoundation framework:\n  " .. table.concat(differing, "\n  "))

    os.tryrm(work)
    print(string.format("AVFOUNDATION_CONTENT_INFORMATION_TEST passed (%d lines agree with the AVFoundation framework)", #oracle))
end
