local emulator = import("revenant.emulator", {anonymous = true})
local firmware = import("revenant.apple.firmware", {anonymous = true})
local layout = import("revenant.apple.device_layout", {anonymous = true})
local macho = import("revenant.apple.macho", {anonymous = true})
local packaging = import("revenant.packaging", {anonymous = true})
local reexport = import("reexport_test", {rootdir = os.scriptdir(), anonymous = true})
local scratch = import("revenant.workspace", {anonymous = true}).scratch
local scheduler = import("core.base.scheduler")

local DEVICE = "iPhone4,1"
local RELEASE = "6.1.3"
local BUILD = "10B329"
local CACHE = "/System/Library/Caches/com.apple.dyld/dyld_shared_cache_armv7"
local PROBE = "/usr/bin/revenant-gateway-probe"
local INSTALLER = "/usr/bin/revenant-gateway-install"
local STAGED = "/private/var/mobile/Example"
local INSTALLED = "/private/var/mobile/Applications/Example"
local APPLICATION = "Example.app/Example"
local JOBS = layout.system_folder("launch_daemons")
local LAUNCHD_CONF = "/private/etc/launchd.conf"
local CONVERSION = "-fno-objc-convert-messages-to-runtime-calls"
local VARIANTS = {
    untouched = {flags = {CONVERSION}, lean = true},
    edited = {flags = {CONVERSION}, edited = true},
    installed = {flags = {}, package = true, lean = true},
    frameworks = {package = true, lean = true, frameworks = true},
    swift = {package = true, lean = true, swift = true}
}

local function install(rootfs, file, name)
    local destination = emulator.guest_path(rootfs, name)
    os.mkdir(path.directory(destination))
    os.cp(file, destination)
    os.vrunv("chmod", {"0755", destination})
end

local function compiled(target, folder, source, release, flags)
    local toolchain = target:dep("UIKitGateway"):toolchain("apple-ios")
    local program = path.join(folder, path.basename(source))
    os.vrunv(toolchain:tool("cc"), table.join({"-target", "armv7-apple-ios" .. release, "-isysroot", toolchain:config("sdkdir"),
                                    "-fuse-ld=" .. path.join(target:pkg("ld64"):installdir(), "bin", "ld"),
                                    path.join(os.scriptdir(), "boot", source), "-o", program}, flags))
    return program
end

local function as_xcode_names(target, folder)
    local built = target:dep("GatewaySwiftProbe"):targetfile()
    local program = path.join(folder, "swift-probe")
    os.cp(built, program)
    local arguments = {"-add_rpath", "/usr/lib/swift", "-add_rpath", "@executable_path/Frameworks"}
    for _, library in ipairs(macho.images(macho.read(program))[1].libraries) do
        local name = path.filename(library)
        if library:startswith(layout.lib_root() .. "/") then
            table.join2(arguments, {"-change", library, name:startswith("libswift") and "@rpath/" .. name or "/usr/lib/" .. name})
        end
    end
    os.vrunv("xcrun", table.join("install_name_tool", arguments, program))
    os.vrunv(path.join(target:pkg("ldid"):installdir(), "bin", "ldid"), {"-S", program})
    return program
end

local function framework_program(target, folder)
    local flags = {"-fobjc-arc", "-Wno-unguarded-availability", "-Wno-deprecated-declarations", "-framework", "Foundation", "-framework", "UIKit",
                   "-framework", "Network"}
    for name in io.readfile(path.join(os.scriptdir(), "boot", "frameworks.h")):gmatch("#import <([^/]+)/") do
        table.join2(flags, {"-framework", name})
    end
    return compiled(target, folder, "frameworks.m", "10.0", flags)
end

local function probe(target, folder, variant, gateways)
    if variant.swift then
        return as_xcode_names(target, folder)
    end
    if variant.frameworks then
        return framework_program(target, folder)
    end
    return compiled(target, folder, "probe.m", "10.0", table.join(variant.flags, "-fobjc-arc", "-framework", "Foundation", "-framework", "UIKit",
                                                                  "-DREVENANT_GATEWAY_FOLDER=\"" .. gateways .. "\"",
                                                                  "-DREVENANT_LIBSYSTEM_DRESSED=" .. (variant.package and 1 or 0)))
end

local function packages(target)
    scheduler.co_lock("gateway.packages")
    local debs = target:data("gateway.packages")
    if not debs then
        local output = path.join(scratch(), "gateway-boot", "packages")
        emulator.remove(output)
        packaging.write({target = "revenant-retarget", outputdir = output})
        debs = os.files(path.join(output, "*.deb"))
        target:data_set("gateway.packages", debs)
    end
    scheduler.co_unlock("gateway.packages")
    return debs
end

local function install_package(target, rootfs)
    for _, deb in ipairs(packages(target)) do
        emulator.install_deb(deb, rootfs)
    end
    local commands = {}
    for _, job in ipairs(os.files(path.join(emulator.guest_path(rootfs, JOBS), "*.plist"))) do
        table.insert(commands, "load " .. path.join(JOBS, path.filename(job)) .. "\n")
    end
    io.writefile(emulator.guest_path(rootfs, LAUNCHD_CONF), table.concat(commands))
end

local function boot(target, system, folder, variant)
    local rootfs = path.join(folder, "rootfs")
    emulator.clone(system, rootfs)
    local gateways = path.directory(target:dep("UIKitGateway"):values("gateway.install"))
    local program = probe(target, folder, variant, gateways)
    local command = {PROBE}
    if variant.package then
        install_package(target, rootfs)
        install(rootfs, program, path.join(STAGED, APPLICATION))
        install(rootfs, compiled(target, folder, "install.c", RELEASE, {}), INSTALLER)
        command = {INSTALLER, STAGED, INSTALLED, APPLICATION}
    else
        local additions = target:dep("UIKitGateway")
        for _, library in ipairs(table.join({additions}, additions:orderdeps())) do
            if library:values("gateway.install") then
                install(rootfs, library:targetfile(), library:values("gateway.install"))
            end
        end
        install(rootfs, program, PROBE)
    end
    if variant.edited then
        local cache = emulator.guest_path(rootfs, CACHE)
        os.rm(cache)
        reexport.write(target:dep("reexport-host"):targetfile(), system, path.join(system, CACHE), cache)
    end
    emulator.install_runner(rootfs, target:pkg("emulator-guest"):installdir(), command, 60, RELEASE)
    if variant.lean then
        emulator.lean_run(rootfs)
    end
    local results = emulator.results(rootfs)
    local booted = emulator.boot({emulator = path.join(target:pkg("emulator"):installdir(), "bin", "emulator"),
                                  rootfs = rootfs, identifier = DEVICE, run = folder, cache = emulator.host_cache(DEVICE, BUILD),
                                  tmpdir = path.join(folder, "tmp"), network = "isolated", jailbroken = true, deadline = 900,
                                  stop = function () return os.isfile(path.join(results, "verdict.json")) end})
    local verdict = emulator.verdict(booted.state, results, {frame = booted.frame, errors = booted.errors, scale = booted.scale,
                                                             host_seconds = booted.seconds, reports = emulator.reports(rootfs)})
    local text = ""
    for _, stream in ipairs({"test.stdout", "test.stderr"}) do
        local file = path.join(results, stream)
        text = text .. (os.isfile(file) and io.readfile(file) or "")
    end
    local reports = emulator.reports(rootfs)
    emulator.remove(rootfs)
    emulator.remove(path.join(folder, "tmp"))
    return {text = text, verdict = emulator.describe(verdict), state = verdict.state, log = booted.log, reports = reports}
end

function passes(target, name)
    local system = firmware.rootfs(firmware.required("armv7", RELEASE))
    local folder = path.join(scratch(), "gateway-boot", name)
    emulator.remove(folder)
    os.mkdir(folder)
    local slot = emulator.acquire()
    local result
    local failure
    try {
        function () result = boot(target, system, folder, VARIANTS[name]) end,
        catch {function (errors) failure = errors end}
    }
    emulator.release(slot)
    emulator.remove(path.join(folder, "rootfs"))
    if failure then
        raise(failure)
    end
    print("%s\n%s; the emulator log is %s", result.text, result.verdict, result.log)
    if name == "untouched" then
        return result.state == "crash" and not result.text:find("GATEWAY-DONE", 1, true)
    end
    for _, report in ipairs(result.reports) do
        print("a process ended: %s, %s", report.process, report.reason)
    end
    return result.text:find("GATEWAY-DONE 0", 1, true) ~= nil and #result.reports == 0
end
