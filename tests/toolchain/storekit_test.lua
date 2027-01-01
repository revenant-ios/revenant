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

local IOS_ONLY = {ScenePresentation = true}

function failures(opt)
    local found = {}
    local root = path.absolute(os.projectdir())
    local sources = path.join(root, "frameworks", "Backports", "src", "StoreKit")
    local samples = path.join(root, "frameworks", "Backports", "tests", "StoreKit")
    local client = path.join(samples, "Client", "main.swift")
    local scratch = path.join(root, ".cache", "scratch", "storekit", "host-test")
    os.rm(scratch)
    os.mkdir(scratch)
    local module = path.join(scratch, "module")
    os.mkdir(module)
    local files = {}
    for _, file in ipairs(os.files(path.join(sources, "*.swift"))) do
        if not IOS_ONLY[path.basename(file)] then
            table.insert(files, file)
        end
    end
    local built, errors = xcrun("swiftc", table.join({"-parse-as-library", "-enable-testing", "-module-name", "StoreKit",
        "-emit-module", "-emit-module-path", path.join(module, "StoreKit.swiftmodule"),
        "-emit-library", "-o", path.join(module, "libStoreKit.dylib"),
        "-Xfrontend", "-import-underlying-module", "-framework", "StoreKit"}, files))
    if not built then
        table.insert(found, "the StoreKit sources do not compile for the host: " .. errors)
        os.rm(scratch)
        return found
    end
    local ours = path.join(scratch, "client-ours")
    built, errors = xcrun("swiftc", {"-I", module, "-L", module, "-lStoreKit", "-Xlinker", "-rpath", "-Xlinker", module, "-o", ours, client})
    if not built then
        table.insert(found, "the client does not compile with revenant's StoreKit: " .. errors)
    end
    local apple = path.join(scratch, "client-apple")
    local apple_built, apple_errors = xcrun("swiftc", {"-o", apple, client})
    if not apple_built then
        table.insert(found, "the client does not compile with Apple's StoreKit: " .. apple_errors)
    end
    if built and apple_built then
        local linked = os.iorunv("otool", {"-L", ours})
        if not linked:find("libStoreKit.dylib", 1, true) then
            table.insert(found, "the client is not linked to revenant's StoreKit")
        end
        local ran_ours, out_ours = run(ours, {})
        local ran_apple, out_apple = run(apple, {})
        if not ran_ours or not ran_apple then
            table.insert(found, "the client does not run: revenant " .. tostring(out_ours) .. ", Apple " .. tostring(out_apple))
        elseif out_ours ~= out_apple then
            table.insert(found, "the client prints a different result with revenant's StoreKit than with Apple's:\n"
                .. "revenant:\n" .. out_ours .. "Apple:\n" .. out_apple)
        elseif not out_ours:find("units sorted: [\"Day\", \"Week\", \"Month\", \"Year\"]", 1, true) then
            table.insert(found, "the client did not print the subscription units:\n" .. out_ours)
        end
    end
    local gaps = path.join(samples, "api-gaps.txt")
    digester.check(found, scratch, "StoreKit", sources, gaps, {
        compile = {"-disable-availability-checking", "-Xfrontend", "-import-underlying-module"},
        sdk = digester.baseline_sdk(opt),
    })
    os.rm(scratch)
    return found
end
