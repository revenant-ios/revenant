local digester = import("api_digester", {rootdir = path.join(os.projectdir(), "tests", "toolchain"), anonymous = true})
local programs = import("host_programs", {rootdir = path.join(os.projectdir(), "tests", "toolchain"), anonymous = true})

local function ios_swiftc(args)
    return programs.attempt("xcrun", table.join({"--sdk", "iphoneos", "swiftc"}, args))
end

function failures(opt)
    opt = opt or {}
    local found = {}
    local root = path.absolute(os.projectdir())
    local sources = opt.sources or path.join(root, "frameworks", "Backports", "src", "AuthenticationServices", "Updater")
    local bridge = path.join(sources, "RevenantASBridge")
    local samples = path.join(root, "frameworks", "Backports", "tests", "AuthenticationServices")
    local client = path.join(samples, "Client", "main.swift")
    local scratch = path.join(root, ".cache", "scratch", "authenticationservices", "host-test")
    os.rm(scratch)
    os.mkdir(scratch)
    local sdk = digester.baseline_sdk(opt)
    local target = {"-target", "arm64-apple-ios26.2", "-sdk", sdk}
    local files = os.files(path.join(sources, "*.swift"))
    local ours = path.join(scratch, "ios")
    os.mkdir(ours)
    local built, errors = ios_swiftc(table.join({"-parse-as-library", "-emit-module", "-emit-module-path",
        path.join(ours, "AuthenticationServices.swiftmodule"), "-module-name", "AuthenticationServices",
        "-Xfrontend", "-import-underlying-module", "-disable-availability-checking", "-I", bridge}, target, files))
    if not built then
        table.insert(found, "the AuthenticationServices sources do not compile for iOS: " .. errors)
    else
        local trace = path.join(scratch, "trace.json")
        local typed, typed_errors = ios_swiftc(table.join({"-typecheck", "-I", ours, "-I", bridge,
            "-emit-loaded-module-trace-path", trace}, target, {client}))
        if not typed then
            table.insert(found, "the client does not typecheck for iOS with revenant's AuthenticationServices: " .. typed_errors)
        elseif not io.readfile(trace):find(path.join(ours, "AuthenticationServices.swiftmodule"):gsub("/", "\\/"), 1, true) then
            table.insert(found, "the client does not load revenant's AuthenticationServices module")
        end
    end
    local apple_typed, apple_errors = ios_swiftc(table.join({"-typecheck"}, target, {client}))
    if not apple_typed then
        table.insert(found, "the client does not typecheck for iOS with Apple's AuthenticationServices: " .. apple_errors)
    end
    local host = path.join(scratch, "host")
    os.mkdir(host)
    local host_built, host_errors = programs.swiftc(table.join({"-swift-version", "5", "-emit-library", "-static",
        "-parse-as-library", "-module-name", "AuthenticationServices", "-Xfrontend", "-import-underlying-module",
        "-disable-availability-checking", "-I", bridge, "-o", path.join(host, "libAuthenticationServices.a"),
        "-emit-module-path", path.join(host, "AuthenticationServices.swiftmodule")}, files))
    if not host_built then
        table.insert(found, "the AuthenticationServices module does not compile for the Mac: " .. host_errors)
    else
        programs.same_output({framework = "AuthenticationServices", scratch = host, sources = {client}, programs = {
            {name = "the port's AuthenticationServices module", flags = {"-I", host, "-L", host, "-lAuthenticationServices"}},
        }}, found)
    end
    digester.check(found, scratch, "AuthenticationServices", sources, path.join(samples, "api-gaps.txt"), {
        compile = {"-disable-availability-checking", "-Xfrontend", "-import-underlying-module"},
        search = {bridge},
        sdk = sdk,
    })
    os.rm(scratch)
    return found
end
