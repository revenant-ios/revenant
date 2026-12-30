local tools = path.join(os.scriptdir(), "..", "tools")
local workspace = import("revenant.workspace", {anonymous = true})
local sdkfiles = import("sdk", {rootdir = tools, anonymous = true})
local generate = import("generate", {rootdir = tools, anonymous = true})

function main()
    local home = workspace.fresh("facts-folder")
    os.setenv("REVENANT_CACHE", home)
    local sdk = workspace.sdk()
    local version = sdkfiles.sdk_version(sdk)
    local root = path.join(home, "backports")
    io.writefile(path.join(root, version .. "-0123456789abcdef", "UIKit.tsv"), "facts of earlier tools")
    io.writefile(path.join(root, version .. "-0123456789abcdef.lock"), "")
    io.writefile(path.join(root, "1.0-0123456789abcdef", "UIKit.tsv"), "facts of another SDK")
    local folder = generate.ready(sdk, version, path.join(home, "logs"), {})
    local left = {}
    for _, found in ipairs(os.dirs(path.join(root, "*"))) do
        table.insert(left, path.filename(found))
    end
    table.sort(left)
    local wanted = {"1.0-0123456789abcdef", path.filename(folder)}
    assert(table.concat(left, " ") == table.concat(wanted, " "),
           "one folder of facts must be left for each SDK, wanted " .. table.concat(wanted, " ") .. ", found " .. table.concat(left, " "))
    assert(#os.files(path.join(root, "*")) == 1, "one lock must be left for the SDK, found " .. table.concat(os.files(path.join(root, "*")), " "))
end
