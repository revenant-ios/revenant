local digester = import("api_digester", {rootdir = path.join(os.projectdir(), "tests", "toolchain"), anonymous = true})
local programs = import("host_programs", {rootdir = path.join(os.projectdir(), "tests", "toolchain"), anonymous = true})

local function ios_swiftc(args)
    return programs.attempt("xcrun", table.join({"--sdk", "iphoneos", "swiftc"}, args))
end

function failures(opt)
    local found = {}
    local root = path.absolute(os.projectdir())
    local sources = path.join(root, "frameworks", "Backports", "src", "Translation")
    local samples = path.join(root, "frameworks", "Backports", "tests", "Translation")
    local client = path.join(samples, "Client", "main.swift")
    local scratch = path.join(root, ".cache", "scratch", "translation", "host-test")
    os.rm(scratch)
    os.mkdir(scratch)
    local sdk = digester.baseline_sdk(opt)
    local target = {"-target", "arm64-apple-ios26.2", "-sdk", sdk}
    local files = os.files(path.join(sources, "*.swift"))
    local ours = path.join(scratch, "ios")
    os.mkdir(ours)
    local built, errors = ios_swiftc(table.join({"-parse-as-library", "-emit-module", "-emit-module-path",
        path.join(ours, "Translation.swiftmodule"), "-module-name", "Translation"}, target, files))
    if not built then
        table.insert(found, "the Translation sources do not compile for iOS: " .. errors)
    else
        local trace = path.join(scratch, "trace.json")
        local typed, typed_errors = ios_swiftc(table.join({"-typecheck", "-I", ours, "-emit-loaded-module-trace-path", trace},
            target, {client}))
        if not typed then
            table.insert(found, "the client does not typecheck for iOS with revenant's Translation: " .. typed_errors)
        elseif not io.readfile(trace):find(path.join(ours, "Translation.swiftmodule"):gsub("/", "\\/"), 1, true) then
            table.insert(found, "the client does not load revenant's Translation module")
        end
    end
    local apple_typed, apple_errors = ios_swiftc(table.join({"-typecheck"}, target, {client}))
    if not apple_typed then
        table.insert(found, "the client does not typecheck for iOS with Apple's Translation: " .. apple_errors)
    end
    local host = path.join(scratch, "host")
    os.mkdir(host)
    local host_built, host_errors = programs.swiftc(table.join({"-swift-version", "5", "-emit-library", "-static",
        "-parse-as-library", "-module-name", "Translation", "-o", path.join(host, "libTranslation.a"),
        "-emit-module-path", path.join(host, "Translation.swiftmodule")}, files))
    if not host_built then
        table.insert(found, "the Translation module does not compile for the Mac: " .. host_errors)
    else
        programs.same_output({framework = "Translation", scratch = host, sources = {client}, programs = {
            {name = "the port's Translation module", flags = {"-I", host, "-L", host, "-lTranslation"}},
        }}, found)
    end
    digester.check(found, scratch, "Translation", sources, path.join(samples, "api-gaps.txt"), {
        sdk = sdk,
    })
    os.rm(scratch)
    return found
end
