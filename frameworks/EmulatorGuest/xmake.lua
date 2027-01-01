includes("src/guest", "tests/device/launch")
emulate_cases("guest", path.join(os.scriptdir(), "tests", "emulate"), {"install", "launchd", "output", "fontapp", "pin-leak", "requests"})
