local firmware = import("revenant.apple.firmware", {anonymous = true})
import("core.base.process")

local FRAMEWORKS = "/System/Library/Frameworks/"
local CHANGES = {
    {"/usr/lib/libobjc.A.dylib", "/usr/lib/revenant/objc"},
    {"/usr/lib/libSystem.B.dylib", "/usr/lib/revenant/System"},
    {FRAMEWORKS .. "CoreFoundation.framework/CoreFoundation", "/usr/lib/revenant/CoreFoundation"},
    {FRAMEWORKS .. "Foundation.framework/Foundation", "/usr/lib/revenant/Foundation"},
    {FRAMEWORKS .. "UIKit.framework/UIKit", "/usr/lib/revenant/UIKit"}
}
local PAGE = 4096

function command(system_version, ...)
    local arguments = {system_version}
    for _, change in ipairs(CHANGES) do
        table.insert(arguments, change[1] .. "=" .. change[2])
    end
    return table.join(arguments, ...)
end

local function system_of(folder, release)
    local file = path.join(folder, "SystemVersion-" .. release .. ".plist")
    io.writefile(file, '<plist version="1.0"><dict><key>ProductVersion</key><string>' .. release .. "</string></dict></plist>")
    return file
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

local function wait_for(what, done)
    for _ = 1, 200 do
        if done() then
            return
        end
        os.sleep(50)
    end
    raise("10 seconds passed and %s", what)
end

local function installs_are_seen(program, older, source, folder)
    local applications = path.join(folder, "Applications")
    local staging = path.join(folder, "staging")
    local errors = path.join(folder, "watch.err")
    local function install(name, file)
        local staged = path.join(staging, name)
        os.mkdir(path.join(staged, "Example.app"))
        os.cp(file, path.join(staged, "Example.app", "Example"))
        os.mv(staged, path.join(applications, name))
        return path.join(applications, name, "Example.app", "Example")
    end
    local function changed(file)
        return function () return os.isfile(file) and libraries(file):find("/usr/lib/revenant/UIKit", 1, true) ~= nil end
    end
    os.mkdir(applications)
    local present = install("present", source)
    local cut = path.join(folder, "cut")
    io.writefile(cut, io.readfile(source, {encoding = "binary"}):sub(1, 64), {encoding = "binary"})
    local watcher = process.openv(program, table.join("--watch", command(older, applications)), {stderr = errors})
    try {
        function ()
            wait_for("an application installed before the start is unchanged", changed(present))
            wait_for("an application installed later is unchanged", changed(install("later", source)))
            install("damaged", cut)
            wait_for("an application installed after a damaged one is unchanged", changed(install("next", source)))
            os.rm(path.join(applications, "later"))
            wait_for("an application installed again under the same name is unchanged", changed(install("later", source)))
            os.rm(path.join(applications, "next", "Example.app"))
            os.mkdir(path.join(staging, "New.app"))
            os.cp(source, path.join(staging, "New.app", "Example"))
            os.mv(path.join(staging, "New.app"), path.join(applications, "next", "Example.app"))
            wait_for("an application replaced in its folder is unchanged", changed(path.join(applications, "next", "Example.app", "Example")))
        end,
        finally {function () watcher:kill() watcher:wait(5000) watcher:close() end}
    }
    assert(io.readfile(errors):find("damaged", 1, true), "the damaged application is not named in the log")
end

local function undone(program, older, source, folder)
    local file = path.join(folder, "undone")
    os.cp(source, file)
    local before = io.readfile(file, {encoding = "binary"})
    os.vrunv(program, command(older, file))
    assert(io.readfile(file, {encoding = "binary"}) ~= before, "the file did not change")
    local arguments = {older}
    for _, change in ipairs(CHANGES) do
        table.insert(arguments, change[2] .. "=" .. change[1])
    end
    os.vrunv(program, table.join(arguments, file))
    assert(io.readfile(file, {encoding = "binary"}) == before, "the reverse change does not restore the file byte for byte")
end

local function left_alone(program, older, source, folder)
    local file = path.join(folder, "left")
    local function run(...)
        local arguments = table.join({...}, command(older, file))
        return try {function () return os.iorunv(program, arguments) end, catch {function (errors) return nil, tostring(errors) end}}
    end
    os.cp(source, file)
    os.vrunv(program, {older, FRAMEWORKS .. "UIKit.framework/UIKit=/private/var/revenant/lib/a/UIKit", file})
    local own = io.readfile(file, {encoding = "binary"})
    assert(run("--except", "/private/var/revenant/lib/") == "" and io.readfile(file, {encoding = "binary"}) == own,
           "a program that names a library of the excepted folder is changed")
    assert(run("--except", "/private/var/other/"):trim() == file, "a program that names no library of the excepted folder is unchanged")

    local bytes = io.readfile(source, {encoding = "binary"})
    local uuid = assert(bytes:find("\27\0\0\0\24\0\0\0", 1, true), "%s has no LC_UUID", source)
    local function encrypted(cryptid)
        local text = bytes:sub(1, uuid - 1) .. "\33\0\0\0\24\0\0\0\0\16\0\0\0\16\0\0" .. string.char(cryptid) .. "\0\0\0\0\0\0\0" .. bytes:sub(uuid + 24)
        io.writefile(file, text, {encoding = "binary"})
        return text
    end
    local text = encrypted(1)
    local result = os.execv(program, command(older, file), {try = true, stdout = os.nuldev(), stderr = path.join(folder, "encrypted.err")})
    assert(result ~= 0 and io.readfile(path.join(folder, "encrypted.err")):find("left: the program is encrypted", 1, true),
           "an encrypted program is not refused with the reason")
    assert(io.readfile(file, {encoding = "binary"}) == text, "an encrypted program changed")
    encrypted(0)
    assert(run():trim() == file, "a program whose encryption was removed is unchanged")
end

local function link_is_followed(program, older, source, folder)
    local real = path.join(folder, "stash")
    os.mkdir(path.join(real, "Example.app"))
    os.cp(source, path.join(real, "Example.app", "Example"))
    os.ln(real, path.join(folder, "linked"))
    os.vrunv(program, command(older, path.join(folder, "linked")))
    assert(libraries(path.join(real, "Example.app", "Example")):find("/usr/lib/revenant/UIKit", 1, true), "the folder a named link leads to is unchanged")
end

function passes(target)
    local cache = firmware.cache_of("armv7", "6.1.3")
    local rootfs = cache:sub(1, cache:find("/System/Library/Caches/", 1, true) - 1)
    local folder = path.absolute(path.join(target:autogendir(), "retarget"))
    local program = path.absolute(target:dep("retarget-host"):targetfile())
    os.tryrm(folder)
    os.mkdir(folder)
    local older = system_of(folder, "5.0")
    local own = path.join(rootfs, "System", "Library", "CoreServices", "SystemVersion.plist")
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
            assert(os.iorunv(program, command(own, copy)) == "", "%s: changed on the release whose SDK it was built with", copy)
            os.vrunv(program, command(older, copy))
            assert(libraries(copy) == expected(before), "%s: the libraries are\n%s", copy, libraries(copy))
            assert(os.filesize(copy) == os.filesize(source), "%s: the size changed", copy)
            assert(os.iorunv("stat", {"-f", "%Lp", copy}):trim() == "751", "%s: the mode changed", copy)
            local digest = io.readfile(copy, {encoding = "binary"}):find(first_page_digest(copy, folder), 1, true)
            assert(digest == signed, "%s: the signature does not hold the digest of the changed page", copy)
            assert(os.iorunv(program, command(older, copy)) == "", "%s: a second run changes the file again", copy)
            checked = checked + 1
        end
    end
    assert(checked > 0, "no application in the firmware")
    local application = path.join(folder, "Example.app")
    local nested = path.join(application, "Frameworks", "Nested.framework", "Nested")
    os.mkdir(path.directory(nested))
    os.cp(path.join(rootfs, "Applications", "MobileSafari.app", "MobileSafari"), nested)
    io.writefile(path.join(application, "text"), "not a program\n")
    io.writefile(path.join(application, "empty"), "")
    os.ln(nested, path.join(application, "link"))
    assert(os.iorunv(program, command(older, application)):trim() == nested, "a folder's programs are changed, and nothing else")
    assert(io.readfile(path.join(application, "text")) == "not a program\n", "a file that is not a program changed")
    assert(os.islink(path.join(application, "link")), "a link became a file")
    local source = path.join(rootfs, "Applications", "MobileSafari.app", "MobileSafari")
    undone(program, older, source, folder)
    left_alone(program, older, source, folder)
    link_is_followed(program, older, source, folder)
    installs_are_seen(program, older, source, folder)
    os.rm(folder)
    return true
end
