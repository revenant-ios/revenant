local GENERATED = {
    {description = "a package's digest, the output of its own install", pattern = "^packages/[^/]+/[^/]+/port/digest%.lua$"},
    {description = "a Backports skeleton fact the generator writes", pattern = "^frameworks/Backports/tools/lowered%-members%.txt$"},
    {description = "a Backports skeleton fact the generator writes", pattern = "^frameworks/Backports/tools/device%-globals%.txt$"},
    {description = "a Backports skeleton fact the generator writes", pattern = "^frameworks/Backports/tools/device%-members%.txt$"},
    {description = "a Backports skeleton fact the generator writes", pattern = "^frameworks/Backports/tools/device%-unlisted%.txt$"},
    {description = "a Backports skeleton fact the generator writes", pattern = "^frameworks/Backports/tools/shadowed%-classes%.txt$"},
    {description = "the ReactNative coverage report", pattern = "^docs/reference/react%-native/coverage%.md$"},
    {description = "the ReactNative coverage data", pattern = "^frameworks/ReactNative/src/coverage%.json$"},
    {description = "a CI log", pattern = "^tools/ci/data/.*%.log$"},
}

function failures(opt)
    local found = {}
    local repository = path.absolute(os.projectdir())
    local tracked = os.iorunv("git", {"ls-files"}, {curdir = repository}):split("\n", {plain = true})
    for _, file in ipairs(tracked) do
        for _, generated in ipairs(GENERATED) do
            if file:match(generated.pattern) then
                table.insert(found, file .. " is tracked in git, and it is " .. generated.description ..
                    ": a build produces it, so a test that compared it with the sources would compare the fresh output instead")
            end
        end
    end
    return found
end
