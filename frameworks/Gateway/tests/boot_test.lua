local emulator = import("revenant.emulator", {anonymous = true})
local firmware = import("revenant.apple.firmware", {anonymous = true})
local reexport = import("reexport_test", {rootdir = os.scriptdir(), anonymous = true})
local scratch = import("revenant.workspace", {anonymous = true}).scratch

local DEVICE = "iPhone4,1"
local RELEASE = "6.1.3"
local BUILD = "10B329"
local CACHE = "/System/Library/Caches/com.apple.dyld/dyld_shared_cache_armv7"
local PROBE = "/usr/bin/revenant-gateway-probe"

local function install(rootfs, file, name)
    local destination = emulator.guest_path(rootfs, name)
    os.mkdir(path.directory(destination))
    os.cp(file, destination)
    os.vrunv("chmod", {"0755", destination})
end

local function apple_program(target, folder)
    local toolchain = target:dep("UIKitGateway"):toolchain("apple-ios")
    local program = path.join(folder, "probe")
    os.vrunv(toolchain:tool("cc"), {"-target", "armv7-apple-ios10.0", "-isysroot", toolchain:config("sdkdir"),
                                    "-fuse-ld=" .. path.join(target:pkg("ld64"):installdir(), "bin", "ld"),
                                    "-fobjc-arc", "-fno-objc-convert-messages-to-runtime-calls", "-framework", "Foundation", "-framework", "UIKit",
                                    path.join(os.scriptdir(), "boot", "probe.m"), "-o", program})
    return program
end

local function boot(target, system, folder, edited)
    local rootfs = path.join(folder, "rootfs")
    emulator.clone(system, rootfs)
    for _, name in ipairs({"Foundation", "UIKit"}) do
        install(rootfs, target:dep(name .. "Gateway"):targetfile(), "/usr/lib/revenant/lib" .. name .. "Gateway.dylib")
    end
    install(rootfs, apple_program(target, folder), PROBE)
    if edited then
        local cache = emulator.guest_path(rootfs, CACHE)
        os.rm(cache)
        reexport.write(target:dep("reexport-host"):targetfile(), system, path.join(system, CACHE), cache)
    end
    emulator.install_runner(rootfs, target:pkg("emulator-guest"):installdir(), {PROBE}, 60, RELEASE)
    local results = emulator.results(rootfs)
    local booted = emulator.boot({emulator = path.join(target:pkg("emulator"):installdir(), "bin", "emulator"),
                                  rootfs = rootfs, identifier = DEVICE, run = folder, cache = emulator.host_cache(DEVICE, BUILD),
                                  tmpdir = path.join(folder, "tmp"), network = "isolated", scale = emulator.TIME_SCALE, deadline = 900,
                                  stop = function () return os.isfile(path.join(results, "verdict.json")) end})
    local verdict = emulator.verdict(booted.state, results, {frame = booted.frame, errors = booted.errors, scale = booted.scale,
                                                             host_seconds = booted.seconds, reports = emulator.reports(rootfs)})
    local stdout = path.join(results, "test.stdout")
    local text = os.isfile(stdout) and io.readfile(stdout) or ""
    local reports = emulator.reports(rootfs)
    emulator.remove(rootfs)
    emulator.remove(path.join(folder, "tmp"))
    return {text = text, verdict = emulator.describe(verdict), state = verdict.state, log = booted.log, reports = reports}
end

function passes(target, name)
    local edited = name == "edited"
    local system = firmware.rootfs(firmware.required("armv7", RELEASE))
    local folder = path.join(scratch(), "gateway-boot", name)
    emulator.remove(folder)
    os.mkdir(folder)
    local slot = emulator.acquire()
    local result
    local failure
    try {
        function () result = boot(target, system, folder, edited) end,
        catch {function (errors) failure = errors end}
    }
    emulator.release(slot)
    emulator.remove(path.join(folder, "rootfs"))
    if failure then
        raise(failure)
    end
    print("%s\n%s; the emulator log is %s", result.text, result.verdict, result.log)
    if not edited then
        return result.state == "crash" and not result.text:find("GATEWAY-DONE", 1, true)
    end
    for _, report in ipairs(result.reports) do
        print("a process ended: %s, %s", report.process, report.reason)
    end
    return result.text:find("GATEWAY-DONE 0", 1, true) ~= nil and #result.reports == 0
end
