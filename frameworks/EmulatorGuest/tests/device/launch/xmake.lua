if get_config("tests") ~= "device" then
    return
end

add_requires("revenant@emulator-guest", {alias = "emulator-guest"})

target("LaunchCheck")
    add_rules("revenant::app")
    set_default(false)
    add_files("main.m")
    add_mflags("-fobjc-arc")
    add_frameworks("Foundation", "UIKit", "CoreGraphics")
    set_values("app.plist-file", "Info.plist")
    set_values("revenant.version", "1.0")

target("device_guest")
    set_kind("phony")
    set_default(false)
    set_group("device")
    add_deps("LaunchCheck")
    add_packages("emulator-guest")
    add_tests("launch")
    on_test(function (target)
        import("revenant.device")
        import("revenant.device_check")
        import("revenant.emulator")
        local built = target:dep("LaunchCheck")
        local work = path.join(target:autogendir(), "launch")
        os.tryrm(work)
        os.mkdir(path.join(work, "Payload"))
        os.cp(path.join(built:targetdir(), "LaunchCheck.app"), path.join(work, "Payload") .. "/")
        local ipa = path.join(work, "LaunchCheck.ipa")
        os.vrunv("/usr/bin/ditto", {"-c", "-k", "--keepParent", path.join(work, "Payload"), ipa})
        local problems = device_check(device.bind(os.projectdir()), ipa, {
            launcher = path.join(target:pkg("emulator-guest"):installdir(), emulator.launcher()),
            launches = 2, seconds = 5, reports = path.join(work, "reports")})
        for _, problem in ipairs(problems) do
            cprint("${color.error}%s${clear}", problem)
        end
        return #problems == 0
    end)
