local tools = path.join(os.scriptdir(), "..", "tools")
local backports = path.absolute(path.join(os.scriptdir(), ".."))
local data_classes = import("data_classes", {rootdir = tools, anonymous = true})
local skeleton = import("skeleton", {rootdir = tools, anonymous = true})
local facts = import("facts", {rootdir = tools, anonymous = true})
local sdkfiles = import("sdk", {rootdir = tools, anonymous = true})
local workspace = import("revenant.workspace", {anonymous = true})

local FIXTURE = [=[
#import <Foundation/Foundation.h>

@interface DCBase : NSObject <NSCopying, NSSecureCoding>
@property (readonly, copy) NSString *identifier;
@end

@interface DCValue : NSObject <NSCopying, NSSecureCoding>
- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithName:(NSString *)name count:(NSInteger)count;
@property (readonly, copy) NSString *name;
@property (readonly, assign) NSInteger count;
@end

@interface DCIntent : DCBase
- (instancetype)initWithPayload:(NSArray *)payload;
@property (readonly, copy) NSArray *payload;
@end

@interface DCBehaviour : NSObject
- (void)perform;
@end

@interface DCFactory : NSObject
+ (instancetype)factoryWithName:(NSString *)name;
@end

@interface DCNoCoding : NSObject
@property (readonly, copy) NSString *label;
@end

@interface DCHandWritten : NSObject <NSCopying>
@property (readonly, copy) NSString *label;
@end

@interface DCChildOfValue : DCValue
- (instancetype)initWithExtra:(NSString *)extra;
@property (readonly, copy) NSString *extra;
@end
@interface DCCategorised : NSObject <NSCopying, NSSecureCoding>
- (instancetype)initWithTag:(NSString *)tag;
@property (readonly, copy) NSString *tag;
@end
]=]

local MAIN = [=[
#import <Foundation/Foundation.h>
#import "DCFixture.h"
#import "DCGenerated.h"

int main(void)
{
    @autoreleasepool {
        DCValue *value = [[DCValue alloc] initWithName:@"x" count:3];
        DCValue *copy = [value copy];
        if (![value isEqual:copy] || [value hash] != [copy hash] || copy == value) return 1;
        if (![copy.name isEqualToString:@"x"] || copy.count != 3) return 2;
        DCValue *again = [NSKeyedUnarchiver unarchiveObjectWithData:[NSKeyedArchiver archivedDataWithRootObject:value]];
        if (![again isEqual:value] || again.count != 3) return 3;
        DCIntent *intent = [[DCIntent alloc] initWithPayload:@[@1]];
        if (intent.payload.count != 1) return 4;
        DCIntent *intentCopy = [intent copy];
        if (![intentCopy isEqual:intent] || intentCopy.payload.count != 1) return 5;
        printf("ok\n");
    }
    return 0;
}
]=]

local function write_fixture(folder)
    io.writefile(path.join(folder, "DCFixture.h"), FIXTURE)
end

function main()
    local folder = workspace.fresh("data-classes")
    write_fixture(folder)
    local sdk = workspace.sdk()
    local version = sdkfiles.sdk_version(sdk)
    local text = facts.ast_dump(sdk, version, path.join(folder, "DCFixture.h"))
    local known = {DCHandWritten = true, DCCategorised = true}
    local only = data_classes.category_only({"@implementation DCHandWritten", "@implementation DCNoCoding", "@implementation DCOutside (Other)"},
        {"@implementation DCCategorised (DCTagging)", "@implementation DCHandWritten (DCElsewhere)"})
    assert(only.DCCategorised and not only.DCHandWritten and not only.DCOutside and not only.DCNoCoding,
           "only a class with a category in scope and no class @implementation is taken as unimplemented")
    for name in pairs(only) do
        known[name] = nil
    end
    local model = data_classes.model(text, folder, known)
    assert(model.rejected.DCHandWritten == nil and not table.contains(model.generated, "DCHandWritten"),
           "a class that the sources implement is neither generated nor refused")

    local generated = {}
    for _, name in ipairs(model.generated) do
        table.insert(generated, name)
    end
    table.sort(generated)
    assert(table.concat(generated, " ") == "DCBase DCCategorised DCIntent DCNoCoding DCValue",
           "the data classes of the fixture are generated, got " .. table.concat(generated, " "))
    assert(model.rejected.DCChildOfValue and model.rejected.DCChildOfValue:find("no plain initializer", 1, true),
           "a class whose superclass has no plain initializer is refused, since its [super init] would not compile")
    assert(model.rejected.DCBehaviour and model.rejected.DCBehaviour:find("perform", 1, true),
           "a class with an instance method that is not an initializer is refused and says which method")
    assert(model.rejected.DCFactory and model.rejected.DCFactory:find("factoryWithName:", 1, true),
           "a class factory is refused and says which factory")

    local source = model.source
    assert(source:find("@implementation DCValue", 1, true), "DCValue has an implementation")
    assert(source:find("- (instancetype)initWithName:(NSString *)name count:(NSInteger)count", 1, true),
           "the designated initializer of DCValue is implemented with its declared signature")
    assert(source:find("_name = [name copy];", 1, true), "a copy property is stored as a copy")
    assert(source:find("+ (BOOL)supportsSecureCoding", 1, true), "a class that adopts NSSecureCoding supports it")

    local header = path.join(folder, "DCGenerated.h")
    io.writefile(header, "#import <Foundation/Foundation.h>\n")
    local implementation = path.join(folder, "DCGenerated.m")
    io.writefile(implementation, "#import \"DCFixture.h\"\n#import \"DCGenerated.h\"\n#import \"RevenantCoding.h\"\n" .. source)
    io.writefile(path.join(folder, "DCMain.m"), MAIN)

    local staged = workspace.fresh("data-classes-skeleton")
    skeleton.write(staged, {{name = "Fake", import = "", unavailable = {}, rows = {}}}, {}, {}, {}, {}, {}, {}, {},
        {Fake = source}, {}, {exports = {}, extensions = {}, accepted = {}})
    local fake = io.readfile(path.join(staged, "Fake.m"))
    assert(fake:find("@implementation DCValue", 1, true), "the skeleton carries the generated data classes of its framework")
    assert(fake:find("RevenantCoding.h\"", 1, true), "the skeleton imports the coding helpers the generated classes call")

    local coding = path.join(backports, "src", "Intents", "coding")
    local exe = path.join(folder, "dataclasses")
    os.vrunv("/usr/bin/clang", {"-fobjc-arc", "-Wincomplete-implementation", "-Werror=incomplete-implementation", "-I", folder,
        "-I", coding, "-framework", "Foundation", "-o", exe, path.join(folder, "DCMain.m"), implementation,
        path.join(coding, "RevenantCoding.m")})
    assert(os.iorunv(exe, {}) == "ok\n", "the generated data classes behave as their declarations say")
end
