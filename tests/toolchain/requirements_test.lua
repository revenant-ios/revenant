local OWN = {revenant = true, toolchain = true}

local function problem(requirement)
    local repository, name, version = requirement:match("^([%w_-]+)@([%w%._+-]+)%s*(.*)$")
    if not repository then
        return "names no repository, so any of them may answer: write revenant@, toolchain@ or xmake-repo@ before the name"
    end
    if not OWN[repository] and (version:find("%.x") or not version:match("^v?%d+%.%d[%w%.+-]*$")) then
        return "names no exact version of " .. name .. ", so the build takes what the repository offers that day"
    end
end

local function requirements(text)
    local found = {}
    for arguments in text:gmatch("add_requires(%b())") do
        local plain = arguments:gsub("%b{}", "")
        for requirement in plain:gmatch("%(%s*\"([^\"]+)\"") do
            table.insert(found, requirement)
        end
        for requirement in plain:gmatch(",%s*\"([^\"]+)\"") do
            table.insert(found, requirement)
        end
    end
    return found
end

local function refused(text)
    local found = {}
    for _, requirement in ipairs(requirements(text)) do
        local why = problem(requirement)
        if why then
            table.insert(found, "\"" .. requirement .. "\" " .. why)
        end
    end
    return found
end

function failures(opt)
    local found = {}
    for text, count in pairs({
        ["add_requires(\"libpng\")"] = 1,
        ["add_requires(\"libpng 1.6.59\")"] = 1,
        ["add_requires(\"xmake-repo@libpng\")"] = 1,
        ["add_requires(\"xmake-repo@libpng 1.6.x\")"] = 1,
        ["add_requires(\"xmake-repo@libpng v1.6.59\", {alias = \"libpng\"})"] = 0,
        ["add_requires(\"revenant@zlib\", \"zstd\", {alias = \"zlib\"})"] = 1,
        ["add_requires(\"toolchain@llvm 21.1.6\", {alias = \"llvm\"})"] = 0}) do
        if #refused(text) ~= count then
            table.insert(found, text .. " has " .. count .. " refused requirement(s), and the check finds " .. #refused(text))
        end
    end
    local repository = path.absolute(os.projectdir())
    for _, file in ipairs(os.iorunv("git", {"ls-files", "*xmake.lua", "pin.lua"}, {curdir = repository}):trim():split("\n", {plain = true})) do
        for _, line in ipairs(refused(io.readfile(path.join(repository, file)))) do
            table.insert(found, file .. ": " .. line)
        end
    end
    return found
end
