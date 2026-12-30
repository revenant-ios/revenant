local PLANS = {["docs/explanation/target-architecture.md"] = true}
local ROOTS = {frameworks = true, packages = true, docs = true, tests = true, tools = true, examples = true}

local function prose(text)
    local kept, fenced = {}, false
    for _, line in ipairs(text:split("\n", {plain = true, strict = true})) do
        if line:match("^%s*```") then
            fenced = not fenced
        elseif not fenced then
            table.insert(kept, line)
        end
    end
    return table.concat(kept, "\n")
end

local function anchors(file)
    local found = {}
    for line in prose(io.readfile(file)):gmatch("[^\n]+") do
        local title = line:match("^#+ (.*)$")
        if title then
            title = title:gsub("%[([^%]]*)%]%([^%)]*%)", "%1"):trim():lower()
            local anchor = title:gsub("[^%w%-_ \128-\255]", ""):gsub(" ", "-")
            found[anchor] = true
        end
    end
    return found
end

local function tracked()
    local names = {}
    for _, file in ipairs(os.iorunv("git", {"ls-files"}, {curdir = os.projectdir()}):trim():split("\n", {plain = true})) do
        while file and file ~= "." and not names[file] do
            names[file] = true
            file = path.directory(file)
        end
    end
    return names
end

local function refused(document, text, names, components, toolchain)
    local found = {}
    text = prose(text)
    for token in text:gmatch("`([%w_%./+:-]+)`") do
        local place = token:gsub("/+$", "")
        local ours = place:match("^toolchain:(.+)$")
        if ours then
            if not os.exists(path.join(toolchain, ours)) then
                table.insert(found, document .. " names " .. token .. ", which the pinned toolchain does not have")
            end
        elseif ROOTS[place:match("^([%w_-]+)/") or ""] and not names[place] then
            local owner = false
            for _, component in ipairs(components) do
                owner = owner or names[component .. "/" .. place]
            end
            if not owner then
                table.insert(found, document .. " names " .. token .. ", which is not in git")
            end
        end
    end
    for target in text:gmatch("%]%(([^%)%s]+)%)") do
        if not target:find("^%a[%w+.-]*:") then
            local file, anchor = target:match("^([^#]*)#?(.*)$")
            local place = #file > 0 and path.normalize(path.join(path.directory(document), file)):gsub("^%./", "") or document
            if not names[place] then
                table.insert(found, document .. " links to " .. target .. ", which is not in git")
            elseif #anchor > 0 and place:endswith(".md") and not anchors(place)[anchor] then
                table.insert(found, document .. " links to " .. target .. ", and that page has no such heading")
            end
        end
    end
    return found
end

function failures(opt)
    local found = {}
    local names, components = tracked(), {}
    for name in pairs(names) do
        if name:match("^frameworks/[^/]+$") then
            table.insert(components, name)
        end
    end
    for text, count in pairs({
        ["`frameworks/Backports/xmake.lua` `tools/generate.lua` `toolchain:xmake.lua` [a](README.md) [b](https://example.org/x)"] = 0,
        ["`packages/n/no-such-package`"] = 1,
        ["`toolchain:modules/no_such_module.lua`"] = 1,
        ["[a](docs/no-such-page.md)"] = 1,
        ["[a](docs/README.md#no-such-heading)"] = 1,
        ["```\n`packages/n/no-such-package`\n```"] = 0
    }) do
        local answers = refused("README.md", text, names, components, opt.toolchain)
        if #answers ~= count then
            table.insert(found, "the check gives " .. #answers .. " refusals, not " .. count .. ", for: " .. text)
        end
    end
    for name in pairs(names) do
        if name:endswith(".md") and not PLANS[name] then
            table.join2(found, refused(name, io.readfile(name), names, components, opt.toolchain))
        end
    end
    table.sort(found)
    return found
end
