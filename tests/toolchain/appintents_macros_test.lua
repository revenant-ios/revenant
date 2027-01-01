local programs = import("host_programs", {rootdir = path.join(os.projectdir(), "tests", "toolchain"), anonymous = true})

local UNSUPPORTED = {
    {file = "computed_stored.swift", names = "@ComputedProperty is for a computed property"},
    {file = "computed_async.swift", names = "@ComputedProperty is for a synchronous getter"},
    {file = "deferred_stored.swift", names = "@DeferredProperty is for a computed property"},
    {file = "deferred_sync.swift", names = "@DeferredProperty is for an async getter"},
}

function failures(opt)
    local found = {}
    local project = import("core.project.project")
    local package = project.required_package("appintents-macros")
    if not package then
        return {"the project does not require revenant@appintents-macros"}
    end
    local root = path.absolute(os.projectdir())
    local samples = path.join(root, "frameworks", "Backports", "tests", "AppIntentsMacros")
    local scratch = path.join(root, ".cache", "scratch", "swift-macros", "appintents-host-test")
    os.rm(scratch)
    os.mkdir(scratch)
    local plugin = path.join(package:installdir(), "bin", "AppIntentsMacros")
    if not os.isfile(plugin) then
        return {"appintents-macros installs no host plugin at " .. plugin}
    end
    local macros = {"-load-plugin-executable", plugin .. "#AppIntentsMacros"}
    programs.same_output({framework = "AppIntents", scratch = scratch, sources = os.files(path.join(samples, "*.swift")),
                          programs = {{name = "appintents-macros", flags = macros}}}, found)
    programs.refused("appintents-macros", table.join({"-parse-as-library"}, macros), samples, UNSUPPORTED, found)
    os.rm(scratch)
    return found
end
