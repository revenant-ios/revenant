local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local DUMP = path.join(TESTS, "ImageCaptureCore", "constant_dump_main.m")
local TABLE = path.join(BACKPORTS, "tools", "constant-values.txt")

local function clang()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--find", "clang"}):trim()
end

local function macos_sdk()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
end

local function lines_of(text)
    local lines = {}
    for line in string.gmatch(text, "([^\n]*)\n") do
        table.insert(lines, line)
    end
    return lines
end

local function recorded()
    local values = {}
    for _, line in ipairs(lines_of(io.readfile(TABLE))) do
        local name, hex = line:match("^(%S+)\t(%x+)$")
        if name then
            values[name] = hex
        end
    end
    return values
end

function main()
    local work = workspace.fresh("imagecapture-constants")
    local names = {}
    for name, _ in pairs(recorded()) do
        if name:match("^IC") then
            table.insert(names, name)
        end
    end
    table.sort(names)
    assert(#names > 0, "constant-values.txt has no ImageCaptureCore names")
    local list = path.join(work, "names.txt")
    io.writefile(list, table.concat(names, "\n") .. "\n")
    local program = path.join(work, "dump")
    os.vrunv(clang(), {"-fobjc-arc", "-w", "-isysroot", macos_sdk(), "-framework", "Foundation", DUMP, "-o", program})
    local macos = {}
    for _, line in ipairs(lines_of(os.iorunv(program, {list}))) do
        local name, hex = line:match("^(%S+)\t(%S+)$")
        if name then
            macos[name] = hex
        end
    end
    local table_values = recorded()
    local differing = {}
    local present = 0
    for _, name in ipairs(names) do
        if macos[name] and macos[name] ~= "absent" then
            present = present + 1
            if macos[name] ~= table_values[name] then
                table.insert(differing, string.format("%s\n    macOS:    %s\n    recorded: %s", name, macos[name], tostring(table_values[name])))
            end
        end
    end
    assert(present >= 30, "fewer ImageCaptureCore constants read from macOS than expected: " .. present)
    assert(#differing == 0, "the recorded ImageCaptureCore values differ from macOS:\n  " .. table.concat(differing, "\n  "))
    os.tryrm(work)
    print(string.format("IMAGECAPTURE_CONSTANTS_TEST passed (%d recorded values agree with the ImageCaptureCore framework)", present))
end
