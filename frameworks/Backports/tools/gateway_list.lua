local FRAMEWORKS = "/System/Library/Frameworks/"
local PRIVATE = "/System/Library/PrivateFrameworks/"
local SRC = path.absolute(path.join(os.scriptdir(), "..", "src"))

local INSTALLED = {
    System = "/usr/lib/libSystem.B.dylib",
    objc = "/usr/lib/libobjc.A.dylib",
    compression = "/usr/lib/libcompression.dylib",
    sqlite3 = "/usr/lib/libsqlite3.dylib",
    IOKit = FRAMEWORKS .. "IOKit.framework/Versions/A/IOKit",
}

local IN_IOS_6 = {
    "System", "objc", "sqlite3", "IOKit", "Accelerate", "Accounts", "AddressBook", "AddressBookUI", "AudioToolbox", "AVFoundation", "CFNetwork", "CoreBluetooth",
    "CoreData", "CoreFoundation", "CoreGraphics", "CoreImage", "CoreLocation", "CoreMedia", "CoreMIDI", "CoreMotion", "CoreTelephony", "CoreText",
    "CoreVideo", "Foundation", "GameKit", "ImageIO", "MapKit", "MediaPlayer", "MediaToolbox", "MessageUI", "MobileCoreServices", "OpenGLES", "PassKit", "QuartzCore",
    "Security", "Social", "StoreKit", "UIKit", "VideoToolbox",
}

local MOVED_FROM = {
    AVFAudio = {FRAMEWORKS .. "AVFoundation.framework/AVFoundation"},
    CFNetwork = {FRAMEWORKS .. "Foundation.framework/Foundation"},
    CoreFoundation = {FRAMEWORKS .. "Foundation.framework/Foundation"},
    CoreServices = {FRAMEWORKS .. "MobileCoreServices.framework/MobileCoreServices"},
    IOSurface = {PRIVATE .. "IOSurface.framework/IOSurface"},
    JavaScriptCore = {PRIVATE .. "JavaScriptCore.framework/JavaScriptCore"},
}

local PROVIDES = {
    System = {"System"},
    CommonCrypto = {"System"},
    Compression = {"compression"},
    SQLite3 = {"sqlite3"},
    Spatial = {},
    Foundation = {"Foundation", "CoreFoundation", "CFNetwork", "Network", "System", "NaturalLanguage", "ExposureNotification"},
    Graphics = {"CoreGraphics", "CoreImage", "CoreServices", "CoreText", "CoreVideo", "ImageIO", "MapKit", "MobileCoreServices"},
    UIKit = {"UIKit", "Foundation", "QuartzCore", "Symbols", "UniformTypeIdentifiers"},
    TLS = {"Security"},
    AVFoundation = {"AVFoundation", "AVFAudio"},
    AVFAudio = {"AVFAudio", "AVFoundation", "AudioToolbox", "PHASE"},
    MetalKit = {"MetalKit", "ModelIO"},
    Photos = {"Photos", "PhotosUI"},
    HealthKit = {"HealthKit", "HealthKitUI"},
    Contacts = {"Contacts", "AddressBook"},
    MPS = {"MetalPerformanceShaders"},
    MPSGraph = {"MetalPerformanceShadersGraph"},
    FileProvider = {"FileProvider", "UIKit"},
}

local OWN_SOURCES = {
    System = {folder = "libSystem", patterns = {"*.c|RevenantDispatchData.c"}, frameworks = {}},
    UIKit = {folder = "UIKit", patterns = {"*.m", "*.mm", "*.c"}, attached = true, extra = {path.join(SRC, "libSystem", "RevenantVibration.m")}, extra_frameworks = {"AudioToolbox", "CoreText"}},
}

local LINKS = {
    CoreHaptics = {"FoundationBackports", "SystemBackports", "UIKitBackports"},
}

local OBJC = {name = "objcBackports", folder = "libobjc", frameworks = {}, libraries = {}, archives = {}, system = {}}

function backports_gateway_install(owner)
    return INSTALLED[owner] or FRAMEWORKS .. owner .. ".framework/" .. owner
end

local function sources(name)
    local own = OWN_SOURCES[name]
    if name == "objc" then
        own = {folder = "libobjc", patterns = {"*.c"}, frameworks = {}}
    end
    if not own then
        return nil
    end
    local files = table.join({}, own.extra or {})
    for _, pattern in ipairs(own.patterns) do
        table.insert(files, path.join(SRC, own.folder, pattern))
    end
    if own.attached then
        table.join2(files, {path.join(SRC, "attach.c"), path.join(SRC, "setup.c")})
    end
    return files, own
end

function backports_gateway_libraries(rows)
    local libraries = {}
    for _, library in ipairs(table.join({OBJC}, rows)) do
        local name = library.name:gsub("Backports$", "")
        local files, own = sources(name)
        local owners = PROVIDES[name] or {name}
        local installs = {}
        for _, owner in ipairs(owners) do
            table.insert(installs, backports_gateway_install(owner))
        end
        table.insert(libraries, {
            name = name, library = library, owners = owners, installs = installs, sources = files, libraries = LINKS[name],
            frameworks = own and (own.frameworks or table.join(library.frameworks, own.extra_frameworks or {})),
            waits = table.contains(IN_IOS_6, owners[1]) and name ~= "System" and name ~= "objc" and installs[1] or nil
        })
    end
    return libraries
end

function backports_gateway_owners(libraries)
    local owners, byname = {}, {}
    for _, provider in ipairs(libraries) do
        for _, name in ipairs(provider.owners) do
            if not byname[name] then
                byname[name] = {name = name, install = backports_gateway_install(name), in_ios_6 = table.contains(IN_IOS_6, name),
                                moved_from = MOVED_FROM[name] or {}, providers = {}}
                table.insert(owners, byname[name])
            end
            table.insert(byname[name].providers, provider.name)
        end
    end
    return owners
end
