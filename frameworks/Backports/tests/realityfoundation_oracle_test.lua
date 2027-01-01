local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local SOURCES = path.join(BACKPORTS, "src", "RealityFoundation")
local CLIENTS = path.join(TESTS, "realityfoundation")
local SUPPORT = path.join(CLIENTS, "support.swift")

local function swiftc(args)
    os.vrunv("xcrun", table.join({"--sdk", "macosx", "swiftc"}, args))
end

local function run(program)
    return os.iorunv(program, {})
end

local function lines_of(text)
    local lines = {}
    for line in string.gmatch(text, "([^\n]*)\n") do
        table.insert(lines, line)
    end
    return lines
end

local function differences(expected, actual)
    local differing = {}
    local count = math.max(#expected, #actual)
    for index = 1, count do
        if expected[index] ~= actual[index] then
            table.insert(differing, string.format("line %d\n    Apple:   %s\n    backport: %s", index,
                tostring(expected[index]), tostring(actual[index])))
        end
    end
    return differing
end

local function first(items, count)
    local head = {}
    for index = 1, math.min(#items, count) do
        table.insert(head, items[index])
    end
    return table.concat(head, "\n  ")
end

function main()
    local work = workspace.fresh("realityfoundation")
    local ours = path.join(work, "ours")
    os.mkdir(ours)
    local module = {"-parse-as-library", "-suppress-warnings", "-module-name", "RealityFoundation", "-emit-module",
                    "-emit-module-path", path.join(ours, "RealityFoundation.swiftmodule"), "-emit-library",
                    "-o", path.join(ours, "libRealityFoundation.dylib")}
    table.join2(module, os.files(path.join(SOURCES, "*.swift")))
    swiftc(module)
    swiftc({"-parse-as-library", "-I", ours, "-module-name", "RealityKit", "-emit-module",
            "-emit-module-path", path.join(ours, "RealityKit.swiftmodule"), path.join(CLIENTS, "host", "RealityKit.swift")})

    local clients = {}
    for _, file in ipairs(os.files(path.join(CLIENTS, "*.swift"))) do
        if file ~= SUPPORT then
            table.insert(clients, file)
        end
    end
    assert(#clients > 0, "no client programs in " .. CLIENTS)

    local total = 0
    for _, client in ipairs(clients) do
        local topic = path.basename(client)
        local oracle_exe = path.join(work, topic .. ".apple")
        swiftc({"-parse-as-library", SUPPORT, client, "-o", oracle_exe})
        local ours_exe = path.join(work, topic .. ".backport")
        local link = {"-parse-as-library", "-I", ours, "-L", ours, "-lRealityFoundation", "-Xlinker", "-rpath", "-Xlinker", ours}
        local backport_flags = table.join(link, {SUPPORT, client, "-o", ours_exe})
        swiftc(backport_flags)
        local control_exe = path.join(work, topic .. ".control")
        local control_flags = table.join(link, {"-D", "REVENANT_CONTROL", SUPPORT, client, "-o", control_exe})
        swiftc(control_flags)

        local oracle = lines_of(run(oracle_exe))
        assert(#oracle > 0, topic .. ": the Apple program printed nothing")
        local backport = lines_of(run(ours_exe))
        local differing = differences(oracle, backport)
        assert(#differing == 0, string.format("%s differs from Apple's RealityFoundation in %d lines:\n  %s",
            topic, #differing, first(differing, 20)))

        local control = lines_of(run(control_exe))
        assert(#differences(oracle, control) > 0, topic .. ": the perturbed control agrees with Apple, so the comparison measures nothing")

        total = total + #oracle
        print(string.format("REALITYFOUNDATION %s agrees with Apple's RealityFoundation (%d lines)", topic, #oracle))
    end

    os.tryrm(work)
    print(string.format("REALITYFOUNDATION_TEST passed (%d clients, %d lines agree with Apple's RealityFoundation)", #clients, total))
end
