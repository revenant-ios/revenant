local workspace = import("revenant.workspace", {anonymous = true})
local nested_project = import("@addon.toolchain.revenant.nested_project", {anonymous = true})
local data = import("@addon.toolchain.revenant.data", {anonymous = true})

function main()
    local toolchain = data.toolchain()
    local folder = workspace.fresh("nested-backports")
    local log = path.join(folder, "configure.log")
    local lines = {}
    for _, repository in ipairs(import("core.package.repository").repositories()) do
        table.insert(lines, 'add_repositories("' .. repository:name() .. " " .. path.absolute(repository:directory(), os.projectdir()) .. '")')
    end
    nested_project.write(folder, table.join(lines, {
        'includes("' .. toolchain .. '")',
        'set_config("apple_minimum", "6.0")',
        'includes("' .. path.join(toolchain, "includes", "apple-ios") .. '")',
        'includes("' .. path.absolute(path.join(os.scriptdir(), "..")) .. '")'}))
    local status = os.execv(os.programfile(), {"f", "-P", folder, "-c", "-p", "iphoneos", "-a", "armv7", "-m", "release", "-y", "--require=n"},
                            {curdir = folder, envs = {REVENANT_BACKPORTS_LIBRARIES = "FoundationBackports"}, stdout = log, stderr = log, try = true})
    assert(status == 0, "a project that includes only Backports, as the backports and swiftui packages do, does not configure:\n" .. io.readfile(log))
end
