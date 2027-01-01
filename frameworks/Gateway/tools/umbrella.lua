local function sdk_stub(target, install)
    local toolchain = target:toolchain("apple-ios")
    toolchain:load()
    local stub = path.join(toolchain:config("sdkdir"), (install:gsub("%.dylib$", "")) .. ".tbd")
    assert(os.isfile(stub), "target(%s) stands for %s, which has no stub at %s", target:name(), install, stub)
    return stub
end

local function release_stub(target, install)
    local stub = path.join(target:autogendir(), "moved", path.basename(install) .. ".tbd")
    io.writefile(stub, table.concat({
        "--- !tapi-tbd",
        "tbd-version: 4",
        "targets: [ " .. target:arch() .. "-ios ]",
        "install-name: '" .. install .. "'",
        "current-version: 1",
        "compatibility-version: 1",
        "...",
        ""
    }, "\n"))
    return stub
end

function flags(target)
    local stub = sdk_stub(target, target:values("gateway.stands_for"))
    local text = io.readfile(stub)
    for _, version in ipairs({"current", "compatibility"}) do
        target:add("shflags", "-Wl,-" .. version .. "_version," .. (text:match("\n" .. version .. "%-version:%s*([%d.]+)") or "1.0"), {force = true})
    end
    local system = target:values("gateway.in_ios_6") and {stub} or {}
    for _, install in ipairs(table.wrap(target:values("gateway.moved_from"))) do
        table.insert(system, release_stub(target, install))
    end
    local additions = table.wrap(target:values("gateway.library"))
    for _, library in ipairs(target:values("gateway.precedes") and table.join(additions, system) or table.join(system, additions)) do
        target:add("shflags", "-Wl,-reexport_library," .. library, {force = true})
    end
end
