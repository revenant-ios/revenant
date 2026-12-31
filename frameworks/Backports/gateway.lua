includes("tools/gateway_list.lua")

local GATEWAYS = backports_gateway_libraries(backports_libraries())

function backports_gateway_targets()
    local names = {}
    for _, gateway in ipairs(GATEWAYS) do
        table.insert(names, gateway.name .. "Gateway")
    end
    for _, owner in ipairs(backports_gateway_owners(GATEWAYS)) do
        table.insert(names, owner.name .. "Umbrella")
    end
    return names
end

rule("backports.gateway")
    on_config(function (target)
        for _, dependency in ipairs(target:orderdeps()) do
            if dependency:values("backports.provides") then
                target:add("values", "revenant.platform", path.absolute(dependency:targetfile()))
            end
        end
        target:set("values", "gateway.install", import("revenant.apple.device_layout", {anonymous = true}).lib(target:values("backports.package")) .. "/" .. target:filename())
    end)
    before_link(function (target)
        local exports = import("gateway_exports", {rootdir = path.join(os.projectdir(), "frameworks", "Backports", "tools"), anonymous = true})
        target:add("shflags", "-Wl,-exported_symbols_list," .. exports.write(target, table.wrap(target:values("backports.provides"))), {force = true})
    end)
rule_end()

for _, gateway in ipairs(GATEWAYS) do
    target(gateway.name .. "Gateway")
        backports_library_target(gateway.library, {suffix = "Gateway", package = "org.revenant.gateway", sources = gateway.sources, libraries = gateway.libraries, frameworks = gateway.frameworks})
        add_rules("backports.gateway")
        set_default(false)
        set_values("backports.provides", gateway.installs)
        add_defines("REVENANT_GATEWAY")
        if gateway.waits then
            add_defines("REVENANT_SYSTEM_IMAGE=\"" .. gateway.waits .. "\"")
        end
        add_shflags("-Wl,-dead_strip_dylibs", {force = true})
end

for _, owner in ipairs(backports_gateway_owners(GATEWAYS)) do
    target(owner.name .. "Umbrella")
        add_rules("gateway.umbrella")
        set_values("gateway.stands_for", owner.install)
        set_values("gateway.in_ios_6", owner.in_ios_6)
        set_values("gateway.moved_from", owner.moved_from)
        for _, provider in ipairs(owner.providers) do
            add_deps(provider .. "Gateway", {inherit = false})
        end
end
