local firmware = import("revenant.apple.firmware", {anonymous = true})

local FRAMEWORKS = "/System/Library/Frameworks/"
local SYSTEM = {
    SystemGateway = "/usr/lib/libSystem.B.dylib",
    CoreFoundationGateway = FRAMEWORKS .. "CoreFoundation.framework/CoreFoundation",
    FoundationGateway = FRAMEWORKS .. "Foundation.framework/Foundation"
}

function passes(target, release)
    local cache = firmware.cache_of("armv7", release)
    local folder = path.absolute(path.join(target:autogendir(), "cache", release))
    local extended = path.join(folder, path.filename(cache))
    os.tryrm(folder)
    os.mkdir(folder)
    local libraries, links = {}, {}
    for _, name in ipairs(table.orderkeys(SYSTEM)) do
        table.insert(libraries, path.absolute(target:dep(name):targetfile()))
        table.insert(links, SYSTEM[name] .. "=/usr/lib/revenant/lib" .. name .. ".dylib")
    end
    os.vrunv(path.absolute(target:dep("revenant-cache-host"):targetfile()), table.join(cache, extended, libraries, links))
    os.vrunv(path.absolute(target:dep("gateway_verify"):targetfile()), table.join(cache, extended, links))
    os.rm(folder)
    return true
end
