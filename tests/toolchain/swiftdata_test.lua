local digester = import("api_digester", {rootdir = path.join(os.projectdir(), "tests", "toolchain"), anonymous = true})
local programs = import("host_programs", {rootdir = path.join(os.projectdir(), "tests", "toolchain"), anonymous = true})

local function ios_swiftc(args)
    return programs.attempt("xcrun", table.join({"--sdk", "iphoneos", "swiftc"}, args))
end

function failures(opt)
    local found = {}
    local project = import("core.project.project")
    local package = project.required_package("swift-data-macros")
    if not package then
        return {"the project does not require revenant@swift-data-macros"}
    end
    local plugin = path.join(package:installdir(), "bin", "SwiftDataMacros")
    if not os.isfile(plugin) then
        return {"swift-data-macros installs no host plugin at " .. plugin}
    end
    local root = path.absolute(os.projectdir())
    local sources = path.join(root, "frameworks", "Backports", "src", "SwiftData")
    local samples = path.join(root, "frameworks", "Backports", "tests", "SwiftData")
    local client = path.join(samples, "Client", "main.swift")
    local scratch = path.join(root, ".cache", "scratch", "swiftdata", "host-test")
    os.rm(scratch)
    os.mkdir(scratch)
    local sdk = digester.baseline_sdk(opt)
    local target = {"-target", "arm64-apple-ios26.2", "-sdk", sdk}
    local macros = {"-load-plugin-executable", plugin .. "#SwiftDataMacros"}
    local files = os.files(path.join(sources, "*.swift"))
    local ours = path.join(scratch, "ios")
    os.mkdir(ours)
    local built, errors = ios_swiftc(table.join({"-parse-as-library", "-emit-module", "-emit-module-path",
        path.join(ours, "SwiftData.swiftmodule"), "-module-name", "SwiftData"}, target, files))
    if not built then
        table.insert(found, "the SwiftData sources do not compile for iOS: " .. errors)
    else
        local typed, typed_errors = ios_swiftc(table.join({"-typecheck", "-I", ours}, target, macros, {client}))
        if not typed then
            table.insert(found, "the client does not typecheck for iOS with revenant's SwiftData: " .. typed_errors)
        end
    end
    local apple_typed, apple_errors = ios_swiftc(table.join({"-typecheck"}, target, macros, {client}))
    if not apple_typed then
        table.insert(found, "the client does not typecheck for iOS with Apple's SwiftData: " .. apple_errors)
    end
    local host = path.join(scratch, "host")
    os.mkdir(host)
    local host_built, host_errors = programs.swiftc(table.join({"-swift-version", "5", "-emit-library", "-static",
        "-parse-as-library", "-module-name", "SwiftData", "-o", path.join(host, "libSwiftData.a"),
        "-emit-module-path", path.join(host, "SwiftData.swiftmodule")}, macros, files))
    if not host_built then
        table.insert(found, "the SwiftData module does not compile for the Mac: " .. host_errors)
    else
        programs.same_output({framework = "SwiftData", scratch = host, sources = {client}, programs = {
            {name = "the port's SwiftData module", flags = table.join({"-I", host, "-L", host, "-lSwiftData"}, macros)},
        }}, found)
    end
    digester.check(found, scratch, "SwiftData", sources, path.join(samples, "api-gaps.txt"), {
        sdk = sdk,
    })
    os.rm(scratch)
    return found
end
