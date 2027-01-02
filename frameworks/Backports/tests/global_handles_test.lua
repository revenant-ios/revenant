local tools = path.join(os.scriptdir(), "..", "tools")
local skeleton = import("skeleton", {rootdir = tools, anonymous = true})
local workspace = import("revenant.workspace", {anonymous = true})

local ABSENT = "/System/Library/Frameworks/RevenantAbsent.framework/RevenantAbsent"
local PRESENT = "/usr/lib/libSystem.B.dylib"

local HARNESS = [==[
#include <stdio.h>
#include <stddef.h>
#include "revenant_backports.h"
extern char **environ;
static void *absent_value = (void *)0x5a5a;
int main(void)
{
    void *first = NULL, *second = NULL, *copied = NULL;
    revenant_backports_global(&first, sizeof first, "^v", "RevenantAbsentA", "%s", &absent_value);
    revenant_backports_global(&second, sizeof second, "^v", "RevenantAbsentB", "%s", &absent_value);
    revenant_backports_global(&copied, sizeof copied, "^^c", "environ", "%s", NULL);
    printf("absent %%d %%d\n", first == (void *)0x5a5a, second == (void *)0x5a5a);
    printf("present %%d\n", copied == (void *)environ);
    return 0;
}
]==]

local INTERPOSE = [==[
#include <dlfcn.h>
#include <stdio.h>
#include <string.h>
static void *counted_dlopen(const char *path, int mode)
{
    if (path && strstr(path, "RevenantAbsent"))
        fprintf(stderr, "dlopen %s\n", path);
    return dlopen(path, mode);
}
typedef struct {
    const void *replacement;
    const void *original;
} interpose_entry;
__attribute__((used)) static const interpose_entry interposers[] __attribute__((section("__DATA,__interpose"))) = {
    {(const void *)counted_dlopen, (const void *)dlopen},
};
]==]

function main()
    local staged = workspace.fresh("global-handles")
    skeleton.write(staged, {}, {}, {}, {}, {}, {}, {}, {}, nil, nil, {exports = {}, extensions = {}, accepted = {}})
    io.writefile(path.join(staged, "main.m"), string.format(HARNESS, ABSENT, ABSENT, PRESENT))
    io.writefile(path.join(staged, "interpose.c"), INTERPOSE)
    local dylib = path.join(staged, "libinterpose.dylib")
    os.vrunv("xcrun", {"clang", "-dynamiclib", "-Wall", "-o", dylib, path.join(staged, "interpose.c")})
    local program = path.join(staged, "global_handles")
    os.vrunv("xcrun", {"clang", "-fobjc-arc", "-Wall", "-Wno-unused-function", "-I", staged, "-framework", "Foundation", "-o", program,
                       path.join(staged, "registrar.m"), path.join(staged, "main.m")})
    local out = path.join(staged, "stdout.txt")
    local err = path.join(staged, "stderr.txt")
    local code = os.execv(program, {}, {try = true, envs = {DYLD_INSERT_LIBRARIES = dylib}, stdout = out, stderr = err})
    local text = io.readfile(out) or ""
    assert(code == 0 and text:find("absent 1 1", 1, true) and text:find("present 1", 1, true),
           "a global the system lacks is not copied from its fallback, or a global the system has is not copied from it:\n" .. text)
    local escaped = ABSENT:gsub("%p", "%%%0")
    local opened = 0
    for _ in (io.readfile(err) or ""):gmatch("dlopen " .. escaped) do
        opened = opened + 1
    end
    assert(opened == 1, "the image the system lacks is tried " .. opened .. " times for two globals, once is expected:\n" .. (io.readfile(err) or ""))
end
