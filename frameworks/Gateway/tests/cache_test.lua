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
    local program = path.absolute(target:dep("revenant-cache-host"):targetfile())
    os.vrunv(program, table.join(cache, extended, libraries, links))
    os.vrunv(path.absolute(target:dep("gateway_verify"):targetfile()), table.join(cache, extended, links))
    local live, again = path.join(folder, "live"), path.join(folder, "again")
    local make_live = path.absolute(target:dep("gateway_live"):targetfile())
    os.vrunv(make_live, {cache, live, "0x26c5000", "-1"})
    os.vrunv(program, table.join(live, again, libraries, links))
    assert(hash.sha256(again) == hash.sha256(extended), "a cache read from a running system gives another result")
    os.rm(again)
    for _, page in ipairs({"1", "40000"}) do
        os.rm(live)
        os.vrunv(make_live, {cache, live, "0x26c5000", page})
        local accepted = try {function () os.runv(program, table.join(live, again, libraries, links)) return true end}
        assert(not accepted, "a cache with a changed page " .. page .. " is accepted")
    end
    os.rm(folder)
    return true
end
