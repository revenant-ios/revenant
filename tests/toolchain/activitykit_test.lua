local digester = import("api_digester", {rootdir = path.join(os.projectdir(), "tests", "toolchain"), anonymous = true})

local function run(program, args)
    local output, failure
    try { function ()
        output = os.iorunv(program, args)
    end, catch { function (errors)
        failure = tostring(errors)
    end } }
    if failure then
        return false, failure
    end
    return true, output
end

local function xcrun(tool, args)
    return run("xcrun", table.join({tool}, args))
end

local function ios_swiftc(args)
    return run("xcrun", table.join({"--sdk", "iphoneos", "swiftc"}, args))
end

function failures(opt)
    local found = {}
    local root = path.absolute(os.projectdir())
    local sources = path.join(root, "frameworks", "Backports", "src", "ActivityKit")
    local samples = path.join(root, "frameworks", "Backports", "tests", "ActivityKit")
    local scratch = path.join(root, ".cache", "scratch", "activitykit", "host-test")
    local sdk = digester.baseline_sdk(opt)
    os.rm(scratch)
    os.mkdir(scratch)
    local files = os.files(path.join(sources, "*.swift"))
    local module = path.join(scratch, "module")
    os.mkdir(module)
    local built, errors = xcrun("swiftc", table.join({"-parse-as-library", "-enable-testing", "-module-name", "ActivityKit",
        "-emit-module", "-emit-module-path", path.join(module, "ActivityKit.swiftmodule"),
        "-emit-library", "-o", path.join(module, "libActivityKit.dylib")}, files))
    if not built then
        table.insert(found, "the ActivityKit sources do not compile for the host: " .. errors)
    else
        local answers = path.join(scratch, "answers")
        local answers_built, answers_errors = xcrun("swiftc", {"-I", module, "-L", module, "-lActivityKit",
            "-Xlinker", "-rpath", "-Xlinker", module, "-o", answers, path.join(samples, "Answers", "main.swift")})
        if not answers_built then
            table.insert(found, "the answers do not compile with revenant's ActivityKit: " .. answers_errors)
        else
            local ran, out = run(answers, {})
            local expected = io.readfile(path.join(samples, "Answers", "expected.txt"))
            if not ran or out ~= expected then
                table.insert(found, "the answers print a different result from expected.txt:\n" .. tostring(out))
            end
        end
    end
    local ios = path.join(scratch, "ios")
    os.mkdir(ios)
    local ios_target = {"-target", "arm64-apple-ios26.2", "-sdk", sdk}
    local ios_built, ios_errors = ios_swiftc(table.join({"-parse-as-library", "-emit-module",
        "-emit-module-path", path.join(ios, "ActivityKit.swiftmodule"), "-module-name", "ActivityKit",
        "-disable-availability-checking"}, ios_target, files))
    if not ios_built then
        table.insert(found, "the ActivityKit sources do not compile for iOS: " .. ios_errors)
    else
        local client = path.join(samples, "Client", "main.swift")
        local typed, typed_errors = ios_swiftc(table.join({"-typecheck", "-I", ios}, ios_target, {client}))
        if not typed then
            table.insert(found, "the client does not typecheck for iOS with revenant's ActivityKit: " .. typed_errors)
        end
    end
    local apple_typed, apple_errors = ios_swiftc(table.join({"-typecheck"}, ios_target, {path.join(samples, "Client", "main.swift")}))
    if not apple_typed then
        table.insert(found, "the client does not typecheck for iOS with Apple's ActivityKit: " .. apple_errors)
    end
    digester.check(found, scratch, "ActivityKit", sources, path.join(samples, "api-gaps.txt"), {sdk = sdk})
    os.rm(scratch)
    return found
end
