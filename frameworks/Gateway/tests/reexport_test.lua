local firmware = import("revenant.apple.firmware", {anonymous = true})

local FRAMEWORKS = "/System/Library/Frameworks/"
local REEXPORTS = {
    {FRAMEWORKS .. "CoreFoundation.framework/CoreFoundation", "/usr/lib/revenant/libCoreFoundationGateway.dylib"},
    {FRAMEWORKS .. "Foundation.framework/Foundation", "/usr/lib/revenant/libFoundationGateway.dylib"},
    {FRAMEWORKS .. "UIKit.framework/UIKit", "/usr/lib/revenant/libUIKitGateway.dylib"}
}
local BOOT = "/usr/lib/libSystem.B.dylib"

function passes(target, release)
    local cache = firmware.cache_of("armv7", release)
    local folder = path.absolute(path.join(target:autogendir(), "reexport", release))
    os.tryrm(folder)
    os.mkdir(folder)
    local out = path.join(folder, path.filename(cache))
    local program = path.absolute(target:dep("reexport-host"):targetfile())

    local arguments = {cache, out}
    for _, pair in ipairs(REEXPORTS) do
        table.insert(arguments, pair[1])
        table.insert(arguments, pair[2])
    end
    os.vrunv(program, arguments)
    assert(os.filesize(out) == os.filesize(cache), "the reexport changed the cache size")

    local refused = try {function () os.runv(program, {cache, path.join(folder, "boot"), BOOT, "/usr/lib/revenant/x.dylib"}) return true end}
    assert(not refused, "a boot image is accepted for reexport")

    os.rm(folder)
    return true
end
