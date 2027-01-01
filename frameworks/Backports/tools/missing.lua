local generate = import("generate", {rootdir = os.scriptdir(), anonymous = true})
local publics = import("public", {rootdir = os.scriptdir(), anonymous = true})
local libraries = import("libraries", {rootdir = os.scriptdir(), anonymous = true})
local sdkfiles = import("sdk", {rootdir = os.scriptdir(), anonymous = true})
local dyld = import("revenant.apple.dyld", {anonymous = true})
local json = import("core.base.json")

local KINDS = {"class", "C function", "global variable"}
local LABELS = {["class"] = "classes", ["C function"] = "functions", ["global variable"] = "constants"}
local UP_TO_IOS_10 = 10000

local function is_kind(kind)
    for _, known in ipairs(KINDS) do
        if known == kind then
            return true
        end
    end
    return false
end

local function key_of(kind, name)
    return (kind == "class" and "class|" or "symbol|") .. name
end

local function group_of(intro)
    if intro == nil then
        return "none"
    end
    return string.format("iOS %d", math.floor(intro / 1000))
end

local function counters(report, framework, kind)
    report.frameworks[framework] = report.frameworks[framework] or {}
    local found = report.frameworks[framework][kind]
    if found == nil then
        found = {total = 0, missing = 0, missing_to10 = 0}
        report.frameworks[framework][kind] = found
    end
    return found
end

function analyse(entries, provided, device)
    local report = {frameworks = {}, intros = {}, missing = {}}
    local first = {}
    for _, entry in ipairs(entries) do
        local identity = entry.kind .. "|" .. entry.name
        if first[identity] == nil then
            first[identity] = true
            local count = counters(report, entry.framework, entry.kind)
            count.total = count.total + 1
            local key = key_of(entry.kind, entry.name)
            if not provided[key] and not device[key] then
                local to10 = entry.intro == nil or entry.intro <= UP_TO_IOS_10
                count.missing = count.missing + 1
                if to10 then
                    count.missing_to10 = count.missing_to10 + 1
                end
                report.intros[entry.kind] = report.intros[entry.kind] or {}
                local group = group_of(entry.intro)
                report.intros[entry.kind][group] = (report.intros[entry.kind][group] or 0) + 1
                table.insert(report.missing, {kind = entry.kind, framework = entry.framework, intro = entry.intro, name = entry.name})
            end
        end
    end
    return report
end

local function groups_sorted(counts)
    local groups = {}
    for group in pairs(counts) do
        table.insert(groups, group)
    end
    table.sort(groups, function (a, b)
        if a == "none" then
            return false
        elseif b == "none" then
            return true
        end
        return tonumber(a:match("%d+")) < tonumber(b:match("%d+"))
    end)
    return groups
end

function report_text(report)
    local lines = {}
    local names = {}
    for framework in pairs(report.frameworks) do
        table.insert(names, framework)
    end
    table.sort(names)
    table.insert(lines, "missing: public SDK names that no built library exports and the iOS 6.1.3 image does not have")
    table.insert(lines, "to iOS 10: introduced in iOS 10 or earlier, or with no release in the declaration")
    table.insert(lines, "")
    table.insert(lines, string.format("%-30s %-10s %8s %8s %11s", "framework", "kind", "public", "missing", "to iOS 10"))
    for _, framework in ipairs(names) do
        for _, kind in ipairs(KINDS) do
            local count = report.frameworks[framework][kind]
            if count and count.missing > 0 then
                table.insert(lines, string.format("%-30s %-10s %8d %8d %11d", framework, LABELS[kind], count.total, count.missing, count.missing_to10))
            end
        end
    end
    table.insert(lines, "")
    table.insert(lines, "missing by the iOS version that introduced the name")
    for _, kind in ipairs(KINDS) do
        local counts = report.intros[kind] or {}
        local parts = {}
        for _, group in ipairs(groups_sorted(counts)) do
            table.insert(parts, group .. " " .. counts[group])
        end
        table.insert(lines, string.format("%-10s %s", LABELS[kind], #parts > 0 and table.concat(parts, ", ") or "none missing"))
    end
    table.insert(lines, "")
    table.insert(lines, "kind\tframework\tintroduced\tname")
    for _, item in ipairs(report.missing) do
        table.insert(lines, string.format("%s\t%s\t%s\t%s", LABELS[item.kind], item.framework,
            item.intro and group_of(item.intro) or "none", item.name))
    end
    return table.concat(lines, "\n") .. "\n"
end

local function provided_by(libdir)
    local provided = {}
    for _, library in ipairs(libraries.read(libdir)) do
        for name in pairs(library.symbols) do
            local class = name:match("^_OBJC_CLASS_%$_(.+)$")
            if class then
                provided["class|" .. class] = true
            elseif name:sub(1, 1) == "_" and not name:find("^_OBJC_") then
                provided["symbol|" .. name:sub(2)] = true
            end
        end
    end
    return provided
end

local function device_of()
    local device = {}
    for name in pairs(json.decode(io.readfile(generate.device_class_inventory_file())).classes or {}) do
        device["class|" .. name] = true
    end
    for _, library in pairs(dyld.load(generate.device_cache_file()).libraries) do
        for name in pairs(library.exports) do
            if name:sub(1, 1) == "_" then
                device["symbol|" .. name:sub(2)] = true
            end
        end
    end
    return device
end

function main(libdir, file)
    libdir = libdir or path.join(sdkfiles.root(), "build", "iphoneos", "armv7", "release")
    file = file or path.join(sdkfiles.build_root(), "missing.txt")
    local state = generate.prepare()
    local public = publics.build(state.frameworks, state.sdk)
    local unavailable = generate.unavailable_classes_of(state)
    local entries = {}
    for _, framework in ipairs(state.frameworks) do
        for _, row in ipairs(framework.rows) do
            if is_kind(row.kind) and generate.exists_on_ios(row, unavailable) then
                local declared
                if row.kind == "class" then
                    declared = public.classes[row.name]
                else
                    declared = public.symbols[row.name]
                end
                if declared then
                    table.insert(entries, {kind = row.kind, name = row.name, framework = framework.name, intro = row.intro})
                end
            end
        end
    end
    local report = analyse(entries, provided_by(libdir), device_of())
    local text = report_text(report)
    io.writefile(file, text)
    print(text)
    print("missing " .. file)
end
