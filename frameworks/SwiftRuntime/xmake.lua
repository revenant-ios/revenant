includes("tests/swift-runtime")
emulate_cases("swift", path.join(os.scriptdir(), "tests", "emulate"), {"classfields", "classpair", "nsdata"})
