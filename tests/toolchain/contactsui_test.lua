local digester = import("api_digester", {rootdir = path.join(os.projectdir(), "tests", "toolchain"), anonymous = true})
local programs = import("host_programs", {rootdir = path.join(os.projectdir(), "tests", "toolchain"), anonymous = true})

local function ios_swiftc(args)
    return programs.attempt("xcrun", table.join({"--sdk", "iphoneos", "swiftc"}, args))
end

function failures(opt)
    local found = {}
    local root = path.absolute(os.projectdir())
    local sources = path.join(root, "frameworks", "Backports", "src", "ContactsUI")
    local samples = path.join(root, "frameworks", "Backports", "tests", "ContactsUI")
    local scratch = path.join(root, ".cache", "scratch", "contactsui", "host-test")
    local sdk = digester.baseline_sdk(opt)
    local target = {"-target", "arm64-apple-ios26.2", "-sdk", sdk}
    os.rm(scratch)
    os.mkdir(scratch)
    local ours = path.join(scratch, "ours")
    os.mkdir(ours)
    local files = os.files(path.join(sources, "*.swift"))
    local built, errors = ios_swiftc(table.join({"-parse-as-library", "-emit-module", "-emit-module-path",
        path.join(ours, "ContactsUI.swiftmodule"), "-module-name", "ContactsUI", "-disable-availability-checking",
        "-Xfrontend", "-import-underlying-module"}, target, files))
    if not built then
        table.insert(found, "the ContactsUI sources do not compile for iOS: " .. errors)
    else
        local client = path.join(samples, "Client", "main.swift")
        local typed, typed_errors = ios_swiftc(table.join({"-typecheck", "-I", ours}, target, {client}))
        if not typed then
            table.insert(found, "the client does not typecheck for iOS with revenant's ContactsUI: " .. typed_errors)
        end
    end
    local apple_typed, apple_errors = ios_swiftc(table.join({"-typecheck"}, target, {path.join(samples, "Client", "main.swift")}))
    if not apple_typed then
        table.insert(found, "the client does not typecheck for iOS with Apple's ContactsUI: " .. apple_errors)
    end
    digester.check(found, scratch, "ContactsUI", sources, path.join(samples, "api-gaps.txt"), {
        compile = {"-disable-availability-checking", "-Xfrontend", "-import-underlying-module"},
        sdk = sdk,
    })
    os.rm(scratch)
    return found
end
