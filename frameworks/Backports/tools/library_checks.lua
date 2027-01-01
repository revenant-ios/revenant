local STUBS = {"cloudkit_stub", "network_stub", "uti_stub"}

local function last_words(program, arguments)
    local words = {}
    for line in os.iorunv(program, arguments):gmatch("[^\n]+") do
        table.insert(words, line:match("(%S+)$") or "")
    end
    return words
end

local function runtime_name(name)
    return name:find("^__Z") or name:find("^___?cxa_")
end

function hides_its_cxx_runtime(file)
    for _, name in ipairs(last_words("nm", {"-gU", file})) do
        if runtime_name(name) then
            raise("%s exports %s: the C++ runtime is linked into it hidden, so no runtime name may be exported", file, name)
        end
    end
    for _, name in ipairs(last_words("nm", {"-u", file})) do
        if runtime_name(name) then
            raise("%s still imports %s from the C++ runtime; the hidden link should have resolved it", file, name)
        end
    end
    if os.iorunv("otool", {"-L", file}):find("libc++", 1, true) then
        raise("%s still depends on libc++, a second copy of the runtime beside the host's", file)
    end
end

local function exports_its_link_stub(library, file, exported)
    for _, module in ipairs(STUBS) do
        for _, stub in ipairs(import(module, {rootdir = path.join(os.scriptdir(), "..", "src", "Swift"), anonymous = true}).stub()) do
            if stub.library == library.name then
                for _, symbol in ipairs(stub.symbols) do
                    if not exported[symbol] then
                        raise("%s does not export %s, so the link stub generated from %s would not resolve it", file, symbol, module)
                    end
                end
                for _, class in ipairs(stub.objcClasses) do
                    if not exported["_OBJC_CLASS_$_" .. class] then
                        raise("%s does not export the class %s, so the link stub generated from %s would not resolve it", file, class, module)
                    end
                end
            end
        end
    end
end

function backports(library, file)
    import("revenant.apple.backports_versions", {anonymous = true}).check(file)
    local exported = {}
    for _, name in ipairs(last_words("nm", {"-gU", file})) do
        if name:find("St3__1", 1, true) then
            raise("%s exports %s, a std::__1 symbol a Backports dylib must keep hidden", file, name)
        end
        exported[name] = true
    end
    exports_its_link_stub(library, file, exported)
    if library.name == "PhotosBackports" and not os.iorunv("otool", {"-l", file}):find("LC_LOAD_WEAK_DYLIB%s+cmdsize %d+%s+name [^%s]*PhotosUI%.framework/PhotosUI") then
        raise("%s must weak-link PhotosUI, which an iOS 6 device does not have, so a strong link would stop the app from launching", file)
    end
end
