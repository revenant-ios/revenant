package("emulator-guest-release")
    set_homepage("https://github.com/revenant-ios/revenant/tree/main/frameworks/EmulatorGuest")
    set_description("The armv7 programs of emulator-guest as published, for a project that runs on the Mac and has no iOS toolchain")
    set_license("MIT")

    add_urls("https://github.com/revenant-ios/revenant/releases/download/emulator-guest-$(version)/emulator-guest-$(version)-armv7.tar.gz")
    add_versions("1.0.3", "fadddfc6a496f9f12dc0429f93c3214f906e45a131f90a13f7e76df1f8070a1f")
    add_versions("1.0.2", "2f980946758b446e788e1b17ea2a4fc17af0134daeb63dceed0991468a67e8cb")
    add_versions("1.0.1", "c2dd896bf130400c0bc345c3d64469012030c15191eb4e62fa53e4728fc0e8fe")

    on_install("macosx", function (package)
        os.vcp("private", package:installdir())
        os.vcp("licenses", package:installdir())
    end)

    on_test(function (package)
        local folder = package:installdir("private", "var", "revenant", "libexec")
        for _, name in ipairs({"revenant-runner", "revenant-sblaunch", "revenant-shot", "revenant-installer"}) do
            local slices = os.iorunv("xcrun", {"lipo", "-archs", path.join(folder, name)}):trim()
            assert(slices == "armv7", "%s holds %s, not armv7", name, slices)
        end
    end)
