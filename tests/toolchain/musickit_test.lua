local function xcrun(tool, args)
    return try { function ()
        return true, os.iorunv("xcrun", table.join({tool}, args))
    end, catch { function (errors)
        return false, tostring(errors)
    end } }
end

local function run(program, samples)
    return try { function ()
        return true, os.iorunv(program, {samples})
    end, catch { function (errors)
        return false, tostring(errors)
    end } }
end

local function xcrun_sdk(args)
    return try { function ()
        return true, os.iorunv("xcrun", table.join({"--sdk", "iphoneos"}, args))
    end, catch { function (errors)
        return false, tostring(errors)
    end } }
end

local function api_check(root, scratch, found)
    local sources = path.join(root, "frameworks", "Backports", "src", "MusicKit")
    local tests = path.join(root, "frameworks", "Backports", "tests", "MusicKit")
    local work = path.join(scratch, "api")
    local ours = path.join(work, "ours")
    os.mkdir(ours)
    local sdk = os.iorunv("xcrun", {"--sdk", "iphoneos", "--show-sdk-path"}):trim()
    local target = "arm64-apple-ios16.0"
    local built, errors = xcrun_sdk(table.join({"swiftc", "-parse-as-library", "-emit-module", "-emit-module-path",
        path.join(ours, "MusicKit.swiftmodule"), "-module-name", "MusicKit", "-target", target},
        os.files(path.join(sources, "*.swift"))))
    if not built then
        table.insert(found, "the iOS module does not compile for the API check: " .. errors)
        return
    end
    local apple = path.join(work, "apple.json")
    local dumped, dump_errors = xcrun("swift-api-digester", {"-dump-sdk", "-module", "MusicKit", "-sdk", sdk, "-target", target, "-o", apple})
    local diag = path.join(work, "diag.txt")
    local diagnosed, diag_errors = xcrun("swift-api-digester", {"-diagnose-sdk", "-baseline-path", apple, "-I", ours, "-sdk", sdk,
        "-target", target, "-module", "MusicKit", "-o", diag, "-disable-fail-on-error"})
    if not dumped or not diagnosed then
        table.insert(found, "swift-api-digester does not run: " .. tostring(dump_errors) .. tostring(diag_errors))
        return
    end
    local reported = {}
    for line in io.readfile(diag):gmatch("[^\n]+") do
        local text = line:match("^%s*(.-)%s*$")
        if text ~= "" and text:sub(1, 2) ~= "/*" then
            reported[text] = true
        end
    end
    local gaps = {}
    for line in io.readfile(path.join(tests, "api-gaps.txt")):gmatch("[^\n]+") do
        local key = line:match("^(.-)\t")
        gaps[key or line] = true
    end
    for text in pairs(reported) do
        if not gaps[text] then
            table.insert(found, "the interface differs from Apple's and the difference has no reason in api-gaps.txt: " .. text)
        end
    end
    for text in pairs(gaps) do
        if not reported[text] then
            table.insert(found, "api-gaps.txt names a difference the check no longer reports: " .. text)
        end
    end
end

function failures(opt)
    local found = {}
    local root = path.absolute(os.projectdir())
    local sources = path.join(root, "frameworks", "Backports", "src", "MusicKit")
    local samples = path.join(root, "frameworks", "Backports", "tests", "MusicKit")
    local client = path.join(samples, "Client", "main.swift")
    local scratch = path.join(root, ".cache", "scratch", "musickit", "host-test")
    os.rm(scratch)
    os.mkdir(scratch)
    local module = path.join(scratch, "module")
    os.mkdir(module)
    local files = {}
    for _, file in ipairs(os.files(path.join(sources, "*.swift"))) do
        local ios_only = path.filename(file) == "Player.swift" or path.filename(file) == "PlayerWitnesses.swift" or path.filename(file) == "LibraryMedia.swift"
        if not ios_only then
            table.insert(files, file)
        end
    end
    local built, errors = xcrun("swiftc", table.join({"-parse-as-library", "-enable-testing", "-module-name", "MusicKit",
        "-emit-module", "-emit-module-path", path.join(module, "MusicKit.swiftmodule"),
        "-emit-library", "-o", path.join(module, "libMusicKit.dylib")}, files))
    if not built then
        table.insert(found, "the MusicKit sources do not compile for the host: " .. errors)
        os.rm(scratch)
        return found
    end
    local ours = path.join(scratch, "client-ours")
    built, errors = xcrun("swiftc", {"-I", module, "-L", module, "-lMusicKit", "-Xlinker", "-rpath", "-Xlinker", module, "-o", ours, client})
    if not built then
        table.insert(found, "the client does not compile with revenant's MusicKit: " .. errors)
    end
    local apple = path.join(scratch, "client-apple")
    local apple_built, apple_errors = xcrun("swiftc", {"-o", apple, client})
    if not apple_built then
        table.insert(found, "the client does not compile with Apple's MusicKit: " .. apple_errors)
    end
    if built and apple_built then
        local linked = os.iorunv("otool", {"-L", ours})
        if not linked:find("libMusicKit.dylib", 1, true) then
            table.insert(found, "the client is not linked to revenant's MusicKit")
        end
        local ran_ours, out_ours = run(ours, samples)
        local ran_apple, out_apple = run(apple, samples)
        if not ran_ours or not ran_apple then
            table.insert(found, "the client does not run: revenant " .. tostring(out_ours) .. ", Apple " .. tostring(out_apple))
        elseif out_ours ~= out_apple then
            table.insert(found, "the client prints a different result with revenant's MusicKit than with Apple's:\n"
                .. "revenant:\n" .. out_ours .. "Apple:\n" .. out_apple)
        elseif not out_ours:find("song_collection: count=2", 1, true) then
            table.insert(found, "the client did not decode the samples:\n" .. out_ours)
        end
    end
    local requests = path.join(samples, "Requests", "main.swift")
    local requests_bin = path.join(scratch, "client-requests")
    local requests_built, requests_errors = xcrun("swiftc", {"-I", module, "-L", module, "-lMusicKit", "-Xlinker", "-rpath", "-Xlinker", module, "-o", requests_bin, requests})
    if not requests_built then
        table.insert(found, "the request client does not compile with revenant's MusicKit: " .. requests_errors)
    else
        local ran, out = run(requests_bin, samples)
        local expected = io.readfile(path.join(samples, "Requests", "expected.txt"))
        if not ran then
            table.insert(found, "the request client does not run: " .. tostring(out))
        elseif out ~= expected then
            table.insert(found, "the request client prints a different result from expected.txt:\n" .. out)
        end
    end
    local library = path.join(samples, "Library", "main.swift")
    local library_bin = path.join(scratch, "client-library")
    local library_built, library_errors = xcrun("swiftc", {"-I", module, "-L", module, "-lMusicKit", "-Xlinker", "-rpath", "-Xlinker", module, "-o", library_bin, library})
    if not library_built then
        table.insert(found, "the library check does not compile against revenant's MusicKit: " .. library_errors)
    else
        local ran, out = run(library_bin, samples)
        local expected = io.readfile(path.join(samples, "Library", "expected.txt"))
        if not ran or out ~= expected then
            table.insert(found, "the library check prints a different result from expected.txt:\n" .. tostring(out))
        end
    end
    api_check(root, scratch, found)
    os.rm(scratch)
    return found
end
