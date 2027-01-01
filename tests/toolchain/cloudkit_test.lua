local digester = import("api_digester", {rootdir = path.join(os.projectdir(), "tests", "toolchain"), anonymous = true})
local programs = import("host_programs", {rootdir = path.join(os.projectdir(), "tests", "toolchain"), anonymous = true})

local function ios_swiftc(args)
    return programs.attempt("xcrun", table.join({"--sdk", "iphoneos", "swiftc"}, args))
end

function failures(opt)
    local found = {}
    local root = path.absolute(os.projectdir())
    local sources = path.join(root, "frameworks", "Backports", "src", "CloudKit")
    local samples = path.join(root, "frameworks", "Backports", "tests", "CloudKit")
    local gaps = path.join(samples, "api-gaps.txt")
    local scratch = path.join(root, ".cache", "scratch", "cloudkit", "api-digester")
    local sdk = digester.baseline_sdk(opt)
    local target = {"-target", "arm64-apple-ios26.2", "-sdk", sdk, "-disable-availability-checking"}
    os.rm(scratch)
    os.mkdir(scratch)
    digester.check(found, scratch, "CloudKit", sources, gaps, {
        compile = {"-disable-availability-checking", "-Xfrontend", "-import-underlying-module"},
        sdk = sdk,
    })
    local ours = path.join(scratch, "api-CloudKit", "ours")
    local client = path.join(samples, "client.swift")
    local typed, errors = ios_swiftc(table.join({"-typecheck", "-I", ours}, target, {client}))
    if not typed then
        table.insert(found, "the client does not typecheck with revenant's CloudKit: " .. errors)
    end
    local apple_typed, apple_errors = ios_swiftc(table.join({"-typecheck"}, target, {client}))
    if not apple_typed then
        table.insert(found, "the client does not typecheck with Apple's CloudKit: " .. apple_errors)
    end
    os.rm(scratch)
    return found
end
