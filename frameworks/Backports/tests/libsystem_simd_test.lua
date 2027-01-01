local workspace = import("revenant.workspace", {anonymous = true})
local backports = path.absolute(path.join(os.scriptdir(), ".."))

function main()
    local out = workspace.run("backports-tests", "LibSystemSimd")
    local source = path.join(backports, "src", "libSystem")
    local flags = {"-std=gnu11", "-O1", "-Wall", "-Werror", "-I", path.join(backports, "src"), "-I", source}
    local sources = {"RevenantMath.c", "RevenantSimdElementwise.c", "RevenantSimdMatrix.c", "RevenantSimdHalf.c", "RevenantSimdGeometry.c"}
    local objects = {}
    local function compile(file)
        local object = path.join(out, path.basename(file) .. ".o")
        os.vrunv("xcrun", table.join({"clang", "-c"}, flags, {"-o", object, file}))
        table.insert(objects, object)
    end
    compile(path.join(backports, "tests", "libsystem_simd", "main.c"))
    for _, name in ipairs(sources) do
        compile(path.join(source, name))
    end
    local binary = path.join(out, "libsystem_simd")
    os.vrunv("xcrun", table.join({"clang", "-o", binary}, objects))
    local output = os.iorunv(binary)
    io.write(output)
    assert(output:find("checks passed", 1, true), "the libSystem simd fixture did not finish")
end
