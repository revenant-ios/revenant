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
        if path.filename(file) ~= "Player.swift" then
            table.insert(files, file)
        end
    end
    local built, errors = xcrun("swiftc", table.join({"-parse-as-library", "-module-name", "MusicKit",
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
    os.rm(scratch)
    return found
end
