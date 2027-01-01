local firmware = import("revenant.apple.firmware", {anonymous = true})

local FRAMEWORKS = "/System/Library/Frameworks/"
local REEXPORTS = {
    FRAMEWORKS .. "Foundation.framework/Foundation=/private/var/revenant/lib/org.revenant.gateway/libFoundationGateway.dylib",
    FRAMEWORKS .. "UIKit.framework/UIKit=/private/var/revenant/lib/org.revenant.gateway/libUIKitGateway.dylib"
}
local EARLY = {"sbin/launchd", "bin/launchctl", "usr/libexec/amfid", "sbin/mount"}
local REFUSED = FRAMEWORKS .. "CoreFoundation.framework/CoreFoundation"

local function early_programs(rootfs)
    local early = {}
    for _, name in ipairs(EARLY) do
        table.insert(early, path.join(rootfs, name))
    end
    return early
end

function write(program, rootfs, cache, out)
    os.vrunv(path.absolute(program), table.join(cache, out, REEXPORTS, early_programs(rootfs)))
end

function passes(target, release)
    local cache = firmware.cache_of("armv7", release)
    local rootfs = cache:sub(1, cache:find("/System/Library/Caches/", 1, true) - 1)
    local folder = path.absolute(path.join(target:autogendir(), "reexport", release))
    os.tryrm(folder)
    os.mkdir(folder)
    local out = path.join(folder, path.filename(cache))
    local program = path.absolute(target:dep("reexport-host"):targetfile())
    local early = early_programs(rootfs)

    write(program, rootfs, cache, out)
    assert(os.filesize(out) == os.filesize(cache), "the reexport changed the cache size")

    local refused = try {function ()
        os.runv(program, table.join(cache, path.join(folder, "early"), REFUSED .. "=/usr/lib/revenant/x.dylib", early))
        return true
    end}
    assert(not refused, "a framework loaded before the jailbreak is accepted")

    os.rm(folder)
    return true
end
