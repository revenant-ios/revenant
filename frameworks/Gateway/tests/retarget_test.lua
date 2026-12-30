local firmware = import("revenant.apple.firmware", {anonymous = true})

local FRAMEWORKS = "/System/Library/Frameworks/"
local CHANGES = {
    {"/usr/lib/libobjc.A.dylib", "/usr/lib/revenant/objc"},
    {"/usr/lib/libSystem.B.dylib", "/usr/lib/revenant/System"},
    {FRAMEWORKS .. "CoreFoundation.framework/CoreFoundation", "/usr/lib/revenant/CoreFoundation"},
    {FRAMEWORKS .. "Foundation.framework/Foundation", "/usr/lib/revenant/Foundation"},
    {FRAMEWORKS .. "UIKit.framework/UIKit", "/usr/lib/revenant/UIKit"}
}
local PAGE = 4096

function changes()
    local arguments = {}
    for _, change in ipairs(CHANGES) do
        table.insert(arguments, change[1] .. "=" .. change[2])
    end
    return arguments
end

local function libraries(file)
    return (os.iorunv("xcrun", {"otool", "-L", file}):gsub("^[^\n]*\n", ""))
end

local function expected(before)
    for _, change in ipairs(CHANGES) do
        before = before:replace("\t" .. change[1] .. " (", "\t" .. change[2] .. " (", {plain = true})
    end
    return before
end

local function first_page_digest(file, folder)
    local page = path.join(folder, "page")
    io.writefile(page, io.readfile(file, {encoding = "binary"}):sub(1, PAGE), {encoding = "binary"})
    local digest = os.iorunv("shasum", {"-b", page}):match("^%x+")
    return (digest:gsub("%x%x", function (byte) return string.char(tonumber(byte, 16)) end))
end

function passes(target)
    local cache = firmware.cache_of("armv7", "6.1.3")
    local rootfs = cache:sub(1, cache:find("/System/Library/Caches/", 1, true) - 1)
    local folder = path.absolute(path.join(target:autogendir(), "retarget"))
    local program = path.absolute(target:dep("retarget-host"):targetfile())
    os.tryrm(folder)
    os.mkdir(folder)
    local checked = 0
    for _, app in ipairs(os.dirs(path.join(rootfs, "Applications", "*.app"))) do
        local source = path.join(app, path.basename(app))
        if os.isfile(source) then
            local copy = path.join(folder, path.basename(app))
            os.cp(source, copy)
            os.vrunv("chmod", {"0751", copy})
            local before = libraries(copy)
            local signed = io.readfile(copy, {encoding = "binary"}):find(first_page_digest(copy, folder), 1, true)
            assert(signed, "%s: the test finds no digest of the first page to begin with", copy)
            os.vrunv(program, table.join(changes(), copy))
            assert(libraries(copy) == expected(before), "%s: the libraries are\n%s", copy, libraries(copy))
            assert(os.filesize(copy) == os.filesize(source), "%s: the size changed", copy)
            assert(os.iorunv("stat", {"-f", "%Lp", copy}):trim() == "751", "%s: the mode changed", copy)
            local digest = io.readfile(copy, {encoding = "binary"}):find(first_page_digest(copy, folder), 1, true)
            assert(digest == signed, "%s: the signature does not hold the digest of the changed page", copy)
            assert(os.iorunv(program, table.join(changes(), copy)) == "", "%s: a second run changes the file again", copy)
            checked = checked + 1
        end
    end
    assert(checked > 0, "no application in the firmware")
    local text = path.join(folder, "text")
    io.writefile(text, "not a program\n")
    os.vrunv(program, table.join(changes(), text))
    assert(io.readfile(text) == "not a program\n", "a file that is not a program changed")
    os.rm(folder)
    return true
end
