local function open_configurations(text)
    local found = {}
    for arguments in text:gmatch("add_configs(%b())") do
        local name = arguments:match("^%(%s*\"([^\"]+)\"")
        if name and not arguments:find("readonly%s*=%s*true") then
            found[name] = true
        end
    end
    return found
end

local function dependencies(text)
    local found = {}
    local function add(arguments)
        local options = arguments:match("%b{}") or ""
        local names = arguments:gsub("%b{}", "")
        for name in names:gmatch("\"revenant@([%w_-]+)[^\"]*\"") do
            table.insert(found, {name = name, configs = options:match("configs%s*=%s*(%b{})") or ""})
        end
    end
    for arguments in text:gmatch("add_deps(%b())") do
        add(arguments)
    end
    for arguments in text:gmatch(":add(%b())") do
        if arguments:match("^%(%s*\"deps\"") then
            add(arguments)
        end
    end
    return found
end

local function set_at_every_depth(text)
    local found = {}
    for arguments in text:gmatch("add_requireconfs(%b())") do
        local configs = arguments:match("^%(%s*\"%*%*%.\"%s*%.%.") and arguments:match("configs%s*=%s*(%b{})")
        for name in (configs or ""):gmatch("([%w_]+)%s*=") do
            found[name] = true
        end
    end
    return found
end

local function unforwarded(recipes, everywhere)
    local found = {}
    for name, text in table.orderpairs(recipes) do
        local own = open_configurations(text)
        for _, dependency in ipairs(dependencies(text)) do
            for config in table.orderpairs(open_configurations(recipes[dependency.name] or "")) do
                if own[config] and not everywhere[config] and not dependency.configs:find("%f[%w_]" .. config .. "%s*=") then
                    table.insert(found, string.format("%s has the configuration %s and does not pass it to %s, so both forms of %s are built against the same %s",
                        name, config, dependency.name, name, dependency.name))
                end
            end
        end
    end
    return found
end

function failures(opt)
    local found = {}
    local library = "add_configs(\"shared\", {default = false})"
    for _, case in ipairs({
        {"package:add(\"deps\", \"revenant@library\", {alias = \"library\"})", 1},
        {"add_deps(\"revenant@library\")", 1},
        {"package:add(\"deps\", \"revenant@library\", {configs = {unshared = true}})", 1},
        {"package:add(\"deps\", \"revenant@library\", {configs = {shared = package:config(\"shared\") or nil}})", 0},
        {"package:add(\"deps\", \"revenant@other\")", 0}}) do
        local count = #unforwarded({library = library, user = library .. "\n" .. case[1]}, {})
        if count ~= case[2] then
            table.insert(found, case[1] .. " has " .. case[2] .. " configuration(s) not passed on, and the check finds " .. count)
        end
    end
    local repository = path.absolute(os.projectdir())
    local recipes = {}
    for _, file in ipairs(os.files(path.join(repository, "packages", "*", "*", "xmake.lua"))) do
        recipes[path.filename(path.directory(file))] = io.readfile(file)
    end
    local everywhere = set_at_every_depth(io.readfile(path.join(repository, "packages", "apple_sdk.lua")))
    if not everywhere.apple_sdk then
        table.insert(found, "packages/apple_sdk.lua no longer gives apple_sdk to the packages at every depth")
    end
    return table.join(found, unforwarded(recipes, everywhere))
end
