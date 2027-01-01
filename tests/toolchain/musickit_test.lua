local programs = import("host_programs", {rootdir = path.join(os.projectdir(), "tests", "toolchain"), anonymous = true})

local function xcrun(tool, arguments)
    return programs.attempt("xcrun", table.join({tool}, arguments))
end

local function run(program, samples)
    return programs.attempt(program, {samples})
end

local function xcrun_sdk(arguments)
    return programs.attempt("xcrun", table.join({"--sdk", "iphoneos"}, arguments))
end

local digester = import("api_digester", {rootdir = path.join(os.projectdir(), "tests", "toolchain"), anonymous = true})

local function api_check(root, scratch, found, opt)
    local sources = path.join(root, "frameworks", "Backports", "src", "MusicKit")
    local tests = path.join(root, "frameworks", "Backports", "tests", "MusicKit")
    digester.check(found, scratch, "MusicKit", sources, path.join(tests, "api-gaps.txt"),
        {compile = {"-disable-availability-checking"}, sdk = digester.baseline_sdk(opt)})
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
    api_check(root, scratch, found, opt)
    os.rm(scratch)
    return found
end
