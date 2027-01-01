local backports = path.absolute(path.join(os.scriptdir(), ".."))

local function body_from(text, open)
    local depth, at = 0, open
    repeat
        local character = text:sub(at, at)
        if character == "{" then
            depth = depth + 1
        elseif character == "}" then
            depth = depth - 1
        end
        at = at + 1
    until depth == 0 or at > #text
    return text:sub(open, at - 1)
end

local function load_entries(text)
    local entries = {}
    for name, open in text:gmatch("REVENANT_SETUP%(load,%s*([%w_]+)%)%s*()") do
        table.insert(entries, {name = name, body = body_from(text, open)})
    end
    return entries
end

local function violations(text)
    local found = {}
    for _, entry in ipairs(load_entries(text)) do
        for selector in entry.body:gmatch("@selector%((revenant_[%w_:]*)%)") do
            table.insert(found, entry.name .. " names " .. selector)
        end
    end
    return found
end

local FIXTURE = [[
REVENANT_SETUP(load, fixture_bad)
{
    revenant_exchange([UIRefreshControl class], NO, @selector(beginRefreshing), @selector(revenant_beginRefreshing));
}

REVENANT_SETUP(load, fixture_question)
{
    RevenantMissing = ![UITableView instancesRespondToSelector:@selector(isPrefetchingEnabled)];
}

REVENANT_SETUP(start, fixture_start)
{
    revenant_exchange([UIRefreshControl class], NO, @selector(endRefreshing), @selector(revenant_endRefreshing));
}
]]

local caught = violations(FIXTURE)
assert(#caught == 1 and caught[1] == "fixture_bad names revenant_beginRefreshing",
       "the check must find the one load entry that names its own category's method, found " .. #caught)

local found = {}
for _, file in ipairs(os.files(path.join(backports, "src", "**.m"))) do
    for _, message in ipairs(violations(io.readfile(file) or "")) do
        table.insert(found, path.relative(file, backports) .. ": " .. message)
    end
end
assert(#found == 0, "a load entry names a method of its own category, which attach adds later; move the exchange to a start entry:\n  " .. table.concat(found, "\n  "))

print(string.format("SETUP_PHASE_TEST passed (no load entry of %d source files names a method of its own category)", #os.files(path.join(backports, "src", "**.m"))))
