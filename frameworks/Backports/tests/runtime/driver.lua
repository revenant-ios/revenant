import("core.base.json")
import("core.project.config")
import("core.project.project")

local ROOT = path.absolute(path.join(os.scriptdir(), "..", "..", "..", ".."))
local DRIVER = path.join(os.scriptdir(), "driver.lua")
local CASES = path.join(os.scriptdir(), "cases")
local emulator = import("revenant.emulator", {anonymous = true})
local layout = import("revenant.apple.device_layout", {anonymous = true})
local bundle = import("revenant.apple.bundle", {anonymous = true})
local signing = import("revenant.apple.signing", {anonymous = true})

local DEVICE = "iPhone4,1"
local RELEASE = "6.1.3"
local BUILD = "10B329"
local NETWORK = "loopback"
local IDENTIFIER = "org.revenant.backports-runtime"
local BUNDLE = "Applications/RevenantBackportsRuntime.app"
local BINARY = BUNDLE .. "/RevenantBackportsRuntime"
local PRIVACY = "private/var/mobile/Library/TCC"
local SECONDS_TO_START, SECONDS_FOR_A_CASE = 90, 5
local INSTALL = layout.lib("org.revenant.backports"):sub(2)
local OPERATIONS_CONTAINER = "iCloud.org.revenant.operations"
local OPERATIONS_API_TOKEN = "test-api-token"

local shared = {}

local function home_cache()
    return path.join(import("revenant.workspace", {anonymous = true}).scratch(), "runtime-tests")
end

local function firmware_root()
    local firmware = import("revenant.apple.firmware", {anonymous = true})
    return firmware.rootfs(firmware.required("armv7", RELEASE))
end

local function emulator_program(target)
    local package = target:pkg("emulator")
    if not package then
        raise("emulator is not installed for this configuration")
    end
    return path.join(package:installdir(), "bin", "emulator")
end

local function vulkan_driver(target)
    local package = target:pkg("swiftshader")
    if not package then
        raise("swiftshader, which draws for the emulated device, is not installed for this configuration")
    end
    return path.join(package:installdir(), "share", "vulkan", "icd.d", "vk_swiftshader_icd.json")
end

local function require_present(file, message)
    if not os.isfile(file) and not os.isdir(file) then
        raise("%s", message)
    end
end

function parse(text)
    local cases = {}
    local finished = false
    for line in text:gmatch("[^\n]+") do
        local name, mode, outcome, detail = line:match("^REVENANT%-CASE (%S+) (%S+) (%S+) ?(.*)$")
        if name then
            cases[name] = cases[name] or {}
            cases[name][mode] = {outcome = outcome, detail = detail}
        elseif line:match("^REVENANT%-DONE") then
            finished = true
        end
    end
    return cases, finished
end

function guarded(body)
    local failure
    local values = try {
        function ()
            return {body()}
        end,
        catch {
            function (raised)
                failure = tostring(raised or "the body raised nothing")
            end
        }
    }
    if failure or not values then
        return nil, failure or "the body returned nothing"
    end
    return values
end

function once(key, body)
    local entry = shared[key]
    if not entry then
        entry = {done = false}
        shared[key] = entry
        entry.values, entry.failure = guarded(body)
        entry.done = true
    end
    while not entry.done do
        os.sleep(200)
    end
    if not entry.values then
        raise("%s", entry.failure)
    end
    return entry.values[1], entry.values[2], entry.values[3], entry.values[4]
end

function judge(case, cases, finished, description, selection)
    local found = {}
    if selection and #selection > 0 then
        local chosen = false
        for _, name in ipairs(selection) do
            chosen = chosen or name == case
        end
        if not chosen then
            table.insert(found, string.format("%s is not in REVENANT_RUNTIME_CASES (%s), so this run did not execute it", case, table.concat(selection, ",")))
            return found
        end
    end
    if not finished then
        table.insert(found, string.format("the runtime app did not finish on %s %s (%s): %s", DEVICE, RELEASE, BUILD, description))
        return found
    end
    local outcome = cases[case]
    if not outcome then
        table.insert(found, "the runtime app printed no result for " .. case)
        return found
    end
    if not outcome.positive or outcome.positive.outcome ~= "pass" then
        table.insert(found, "the check must pass on iOS " .. RELEASE .. ": " .. (outcome.positive and (outcome.positive.outcome .. ": " .. outcome.positive.detail) or "no result"))
    end
    if not outcome.negative or outcome.negative.outcome ~= "fail" then
        table.insert(found, "the negative control must fail: " .. (outcome.negative and (outcome.negative.outcome .. ": " .. outcome.negative.detail) or "no result"))
    end
    return found
end

local function placed_libraries(target)
    local folder = config.get("backports_libs") or ""
    local given = folder ~= ""
    local built = given and os.files(path.join(folder, "lib*Backports.dylib")) or {}
    if given and #built == 0 then
        raise("no lib*Backports.dylib in %s, the folder --backports_libs names", folder)
    end
    for _, dependency in ipairs(target:orderdeps()) do
        local file = dependency:is_shared() and path.absolute(dependency:targetfile())
        if file and (path.filename(file):find("^lib.*Probe%.dylib$") or not given and path.filename(file):find("^lib.*Backports%.dylib$")) then
            table.insert(built, file)
        end
    end
    table.sort(built)
    return built
end

local function revenant_dependencies(file)
    local found = {}
    local own = os.iorunv("xcrun", {"otool", "-D", file}):match("\n(%S+)%s*$")
    for line in os.iorunv("xcrun", {"otool", "-L", file}):gmatch("[^\n]+") do
        local relative = line:match("^%s+(@%a+_?%a*/%S+)")
        if relative == own then
            own = nil
            relative = nil
        end
        if relative then
            raise("%s links %s, a path the guest resolves against the loading image, which the harness cannot place in the rootfs: link it by its install name under the device layout's lib folder", path.filename(file), relative)
        end
        local name = line:match("^%s+(" .. layout.pattern_of(layout.lib_root()) .. "/%S+)")
        if name == own then
            own = nil
            name = nil
        end
        if name and not name:find("^" .. layout.pattern_of(layout.lib("org.revenant.backports")) .. "/") then
            table.insert(found, name)
        end
    end
    return found
end

local function locate_dependency(name)
    for _, package in pairs(project.required_packages()) do
        local installed = package:installdir()
        local candidate = installed and layout.within(path.join(installed, "share", "root"), name)
        if candidate and os.isfile(candidate) then
            return candidate
        end
    end
    raise("%s is needed by a Backports library, and no package this project requires installs it", name)
end

local function dependency_closure(libraries)
    local result = {}
    local seen = {}
    local queue = {}
    for _, library in ipairs(libraries) do
        table.insert(queue, library)
    end
    while #queue > 0 do
        local file = table.remove(queue)
        for _, name in ipairs(revenant_dependencies(file)) do
            if not seen[name] then
                seen[name] = true
                local source = locate_dependency(name)
                table.insert(result, {source = source, name = name})
                table.insert(queue, source)
            end
        end
    end
    table.sort(result, function (a, b) return a.name < b.name end)
    return result
end

local function case_names()
    local names = {}
    for _, file in ipairs(os.files(path.join(CASES, "*.m"))) do
        for name in io.readfile(file):gmatch("REVENANT_CASE%(([%w_]+)%)") do
            table.insert(names, name)
        end
    end
    table.sort(names)
    return names
end

local function ldid_program()
    for _, package in pairs(project.required_packages()) do
        if package:name() == "ldid" then
            return path.join(package:installdir(), "bin", "ldid")
        end
    end
    raise("the ldid package is not required, so the runtime app cannot be signed with its entitlements")
end

local function grant_photos(rootfs)
    local folder = emulator.guest_path(rootfs, PRIVACY)
    os.mkdir(folder)
    local database = path.join(folder, "TCC.db")
    os.vrunv("sqlite3", {database, "CREATE TABLE admin (key TEXT PRIMARY KEY NOT NULL, value INTEGER NOT NULL);"
        .. "INSERT INTO admin VALUES ('version', 4);"
        .. "CREATE TABLE access (service TEXT NOT NULL, client TEXT NOT NULL, client_type INTEGER NOT NULL, allowed INTEGER NOT NULL, prompt_count INTEGER NOT NULL, CONSTRAINT key PRIMARY KEY (service, client, client_type));"
        .. "CREATE TABLE access_times (service TEXT NOT NULL, client TEXT NOT NULL, client_type INTEGER NOT NULL, last_used_time INTEGER NOT NULL, CONSTRAINT key PRIMARY KEY (service, client, client_type));"
        .. "CREATE TABLE access_overrides (service TEXT PRIMARY KEY NOT NULL);"
        .. "INSERT INTO access VALUES ('kTCCServicePhotos', '" .. IDENTIFIER .. "', 0, 1, 0);"})
    for _, file in ipairs({folder, database}) do
        os.vrunv("xattr", {"-w", "hfsfuse.record.owner_id", "501", file})
        os.vrunv("xattr", {"-w", "hfsfuse.record.group_id", "501", file})
    end
end

local function execute(program, firmware, libraries, app, guest, folder, saved, dependencies, selection, vulkan)
    local started = os.mclock()
    local rootfs = path.join(folder, "rootfs")
    emulator.clone(firmware, rootfs)
    local destination = emulator.guest_path(rootfs, INSTALL)
    os.mkdir(destination)
    for _, library in ipairs(libraries) do
        os.cp(library, path.join(destination, path.filename(library)))
    end
    for _, dependency in ipairs(dependencies or {}) do
        local installed = emulator.guest_path(rootfs, dependency.name)
        os.mkdir(path.directory(installed))
        os.vrunv("cp", {"-L", dependency.source, installed})
    end
    local binary = emulator.guest_path(rootfs, BINARY)
    os.mkdir(path.directory(binary))
    os.cp(app, binary)
    signing.sign(ldid_program(), binary, {entitlements = path.join(os.scriptdir(), "app", "runtime.entitlements")})
    os.vrunv("chmod", {"0755", binary})
    bundle.write_plist(emulator.guest_path(rootfs, BUNDLE .. "/Info.plist"), {
        CFBundleIdentifier = IDENTIFIER, CFBundleExecutable = path.filename(BINARY), CFBundleName = path.filename(BINARY),
        CFBundleDisplayName = path.filename(BINARY), CFBundlePackageType = "APPL", CFBundleVersion = "1",
        CKAPITokens = {[OPERATIONS_CONTAINER] = OPERATIONS_API_TOKEN}})
    emulator.register_application(rootfs, BUNDLE)
    grant_photos(rootfs)
    local arguments = {"/" .. BINARY}
    if selection and #selection > 0 then
        table.insert(arguments, "--cases")
        table.insert(arguments, table.concat(selection, ","))
    end
    emulator.install_runner(rootfs, guest, arguments, SECONDS_TO_START + SECONDS_FOR_A_CASE * (selection and #selection > 0 and #selection or #case_names()), RELEASE)
    local results = emulator.results(rootfs)
    local verdict_file = path.join(results, "verdict.json")
    local slot = emulator.acquire()
    local booted = try {
        function ()
            return emulator.boot({emulator = program, rootfs = rootfs, identifier = DEVICE, run = folder,
                                  cache = emulator.host_cache(DEVICE, BUILD),
                                  tmpdir = path.join(folder, "tmp"), network = NETWORK, icd = vulkan,
                                  scale = emulator.time_scale(), deadline = 900,
                                  stop = function ()
                                      return os.isfile(verdict_file)
                                  end})
        end,
        catch {
            function (errors)
                emulator.release(slot)
                emulator.remove(rootfs)
                emulator.remove(path.join(folder, "tmp"))
                raise(errors)
            end
        }
    }
    emulator.release(slot)
    local verdict = emulator.verdict(booted.state, results, {frame = booted.frame, errors = booted.errors,
                                                             scale = booted.scale, host_seconds = booted.seconds,
                                                             reports = emulator.reports(rootfs)})
    local stdout = path.join(results, "test.stdout")
    local text = os.isfile(stdout) and io.readfile(stdout) or ""
    os.cp(results, path.join(folder, "results"))
    io.writefile(path.join(folder, "app.stdout"), text)
    emulator.remove(rootfs)
    emulator.remove(path.join(folder, "tmp"))
    local cases, finished = parse(text)
    local description = emulator.describe(verdict) .. "; the emulator log is " .. tostring(booted.log)
    if finished then
        json.savefile(saved, cases)
        cprint("${dim}runtime run on %s %s in %.1f host s at time scale %s, %s", DEVICE, RELEASE,
               (os.mclock() - started) / 1000, booted.scale, emulator.describe(verdict))
    end
    return cases, finished, description
end

local function file_hash(file)
    return hash.sha256(file)
end

local function text_hash(text)
    return hash.strhash128(text)
end

local function tree_hash(folder)
    local parts = {}
    for _, file in ipairs(os.files(path.join(folder, "**"))) do
        table.insert(parts, path.relative(file, folder) .. "=" .. file_hash(file))
    end
    if #parts == 0 then
        raise("no files under %s to fingerprint", folder)
    end
    table.sort(parts)
    return text_hash(table.concat(parts, "\n"))
end

local function image_hash(folder)
    local parts = {path.absolute(folder)}
    local version = path.join(folder, "System", "Library", "CoreServices", "SystemVersion.plist")
    if os.isfile(version) then
        table.insert(parts, file_hash(version))
    end
    for _, entry in ipairs(os.files(path.join(folder, "*"))) do
        table.insert(parts, string.format("%s %s %s", path.filename(entry), os.filesize(entry), os.mtime(entry)))
    end
    for _, entry in ipairs(os.dirs(path.join(folder, "*"))) do
        table.insert(parts, string.format("%s/ %s", path.filename(entry), os.mtime(entry)))
    end
    return text_hash(table.concat(parts, "\n"))
end

function parse_selection(text, known)
    local chosen, seen = {}, {}
    for name in (text or ""):gmatch("[^,%s]+") do
        if not seen[name] then
            seen[name] = true
            table.insert(chosen, name)
        end
    end
    local present = {}
    for _, name in ipairs(known) do
        present[name] = true
    end
    for _, name in ipairs(chosen) do
        if not present[name] then
            raise("REVENANT_RUNTIME_CASES names %s, which is not a runtime case", name)
        end
    end
    table.sort(chosen)
    return chosen
end

local function acquire(lock, key)
    local started = os.mclock()
    local announced
    while not lock:trylock() do
        if not announced or os.mclock() - announced >= 30000 then
            local holder = path.join(home_cache(), key .. ".holder")
            local who = os.isfile(holder) and json.loadfile(holder) or {}
            cprint("${dim}runtime run %s waits for the lock held by the run in %s since %s (%d s so far)",
                   key, who.worktree or "an unknown worktree", who.since or "an unknown time",
                   (os.mclock() - started) // 1000)
            announced = os.mclock()
        end
        os.sleep(1000)
    end
end

function fingerprint(app, guest, libraries, program, firmware, dependencies, selection)
    local identity = {
        dependencies = {},
        program = file_hash(program),
        app = file_hash(app),
        guest = tree_hash(layout.within(guest, layout.libexec())),
        driver = file_hash(DRIVER),
        cases = text_hash(table.concat(case_names(), "\n")),
        selection = table.concat(selection or {}, ","),
        network = NETWORK,
        image = image_hash(firmware),
        libraries = {},
    }
    for _, library in ipairs(libraries) do
        table.insert(identity.libraries, file_hash(library))
    end
    for _, dependency in ipairs(dependencies or {}) do
        table.insert(identity.dependencies, dependency.name .. "=" .. file_hash(dependency.source))
    end
    local key = text_hash(table.concat({identity.program, identity.app, identity.guest, identity.driver,
                                        identity.cases, identity.selection, identity.network, identity.image, table.concat(identity.libraries, ";"),
                                        table.concat(identity.dependencies, ";")}, ";"))
    return {identity = identity, key = key}
end

local function run(app, guest, program, libraries, vulkan)
    program = path.absolute(program)
    local firmware = firmware_root()
    local dependencies = dependency_closure(libraries)
    local selection = parse_selection(os.getenv("REVENANT_RUNTIME_CASES"), case_names())
    local fingerprinted = fingerprint(app, guest, libraries, program, firmware, dependencies, selection)
    local identity, key = fingerprinted.identity, fingerprinted.key
    local folder = path.join(home_cache(), key)
    local saved = path.join(folder, "cases.json")
    if os.isfile(saved) then
        return json.loadfile(saved), true, "", selection
    end
    os.mkdir(folder)
    json.savefile(path.join(folder, "identity.json"), identity)
    cprint("${dim}runtime run %s: app %s, image %s", key, path.absolute(app), path.absolute(firmware))
    return once(key, function ()
        local lock = io.openlock(path.join(home_cache(), key .. ".lock"))
        acquire(lock, key)
        local holder = path.join(home_cache(), key .. ".holder")
        json.savefile(holder, {worktree = ROOT, since = os.date("%Y-%m-%d %H:%M:%S"), cases = case_names()})
        local values, failure = guarded(function ()
            if os.isfile(saved) then
                return json.loadfile(saved), true, ""
            end
            return execute(program, firmware, libraries, app, guest, folder, saved, dependencies, selection, vulkan)
        end)
        os.tryrm(holder)
        lock:unlock()
        lock:close()
        if not values then
            raise(failure)
        end
        return values[1], values[2], values[3], selection
    end)
end

function failures(case, target)
    local found = {}
    local values, failure = guarded(function ()
        local app = path.absolute(target:dep("backports_runtime_app"):targetfile())
        local program = emulator_program(target)
        require_present(program, "the emulator package has no program")
        require_present(app, "the runtime app is not built: xmake build -P . backports_runtime_app")
        local guest = target:pkg("emulator-guest")
        if not guest then
            raise("emulator-guest is not installed for this configuration")
        end
        return run(app, guest:installdir(), program, placed_libraries(target), vulkan_driver(target))
    end)
    if not values or values[1] == nil then
        table.insert(found, failure or "the runtime run returned no results")
        return found
    end
    return judge(case, values[1], values[2], values[3], values[4])
end
