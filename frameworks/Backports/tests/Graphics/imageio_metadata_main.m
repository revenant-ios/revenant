#import <Foundation/Foundation.h>
#import <ImageIO/ImageIO.h>
#include "ImageIOMetadataKeys.h"

static void line(NSString *text)
{
    printf("%s\n", text.UTF8String);
    fflush(stdout);
}

static NSString *str(CFTypeRef value)
{
    return value ? [NSString stringWithFormat:@"%@", (__bridge id)value] : @"(nil)";
}

static NSString *summary(CGImageMetadataTagRef tag);

static NSString *valueSummary(CFTypeRef value)
{
    if (!value)
        return @"(nil)";
    if (CFGetTypeID(value) == CGImageMetadataTagGetTypeID())
        return summary((CGImageMetadataTagRef)value);
    if (CFGetTypeID(value) == CFStringGetTypeID())
        return (__bridge NSString *)value;
    if (CFGetTypeID(value) == CFArrayGetTypeID()) {
        NSMutableArray *parts = [NSMutableArray array];
        for (id item in (__bridge NSArray *)value)
            [parts addObject:valueSummary((__bridge CFTypeRef)item)];
        return [NSString stringWithFormat:@"[%@]", [parts componentsJoinedByString:@", "]];
    }
    if (CFGetTypeID(value) == CFDictionaryGetTypeID()) {
        NSMutableArray *parts = [NSMutableArray array];
        NSDictionary *dictionary = (__bridge NSDictionary *)value;
        for (NSString *key in [[dictionary allKeys] sortedArrayUsingSelector:@selector(compare:)])
            [parts addObject:[NSString stringWithFormat:@"%@=%@", key, valueSummary((__bridge CFTypeRef)dictionary[key])]];
        return [NSString stringWithFormat:@"{%@}", [parts componentsJoinedByString:@", "]];
    }
    return str(value);
}

static NSString *summary(CGImageMetadataTagRef tag)
{
    CGImageMetadataType type = CGImageMetadataTagGetType(tag);
    NSString *name = (__bridge_transfer NSString *)CGImageMetadataTagCopyName(tag);
    NSString *uri = (__bridge_transfer NSString *)CGImageMetadataTagCopyNamespace(tag);
    NSString *prefix = (__bridge_transfer NSString *)CGImageMetadataTagCopyPrefix(tag);
    NSString *value = nil;
    CFTypeRef copied = CGImageMetadataTagCopyValue(tag);
    value = valueSummary(copied);
    if (copied)
        CFRelease(copied);
    NSMutableArray *qualifiers = [NSMutableArray array];
    CFArrayRef qualifierList = CGImageMetadataTagCopyQualifiers(tag);
    for (id qualifier in (__bridge NSArray *)qualifierList ?: @[])
        [qualifiers addObject:summary((__bridge CGImageMetadataTagRef)qualifier)];
    if (qualifierList)
        CFRelease(qualifierList);
    return [NSString stringWithFormat:@"%@:%@ ns=%@ type=%d value=%@ qualifiers=%@", prefix, name, uri, (int)type, value,
            [qualifiers componentsJoinedByString:@";"]];
}

static void enumerateLines(CGImageMetadataRef metadata, CFStringRef root, BOOL recursive, NSString *label)
{
    NSMutableArray *lines = [NSMutableArray array];
    CFDictionaryRef options = recursive ? (__bridge CFDictionaryRef)@{(__bridge NSString *)kCGImageMetadataEnumerateRecursively: @YES} : NULL;
    CGImageMetadataEnumerateTagsUsingBlock(metadata, root, options, ^bool(CFStringRef path, CGImageMetadataTagRef tag) {
        [lines addObject:[NSString stringWithFormat:@"%@ @ %@ %@", label, (__bridge NSString *)path, summary(tag)]];
        return true;
    });
    for (NSString *text in [lines sortedArrayUsingSelector:@selector(compare:)])
        line(text);
}

static NSString *canonicalElement(NSXMLNode *node)
{
    if (node.kind == NSXMLTextKind)
        return [node.stringValue stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (node.kind != NSXMLElementKind)
        return @"";
    NSXMLElement *element = (NSXMLElement *)node;
    NSMutableArray *attributes = [NSMutableArray array];
    for (NSXMLNode *attribute in element.attributes) {
        if ([attribute.name hasPrefix:@"x:xmptk"])
            continue;
        [attributes addObject:[NSString stringWithFormat:@"%@=%@", attribute.URI ? [attribute.URI stringByAppendingFormat:@"#%@", attribute.localName] : attribute.name, attribute.stringValue]];
    }
    NSMutableArray *children = [NSMutableArray array];
    for (NSXMLNode *child in element.children) {
        NSString *text = canonicalElement(child);
        if (text.length)
            [children addObject:text];
    }
    BOOL ordered = [element.localName isEqualToString:@"Seq"];
    if (!ordered)
        children = [[children sortedArrayUsingSelector:@selector(compare:)] mutableCopy];
    NSString *name = element.URI ? [element.URI stringByAppendingFormat:@"#%@", element.localName] : element.name;
    [attributes sortUsingSelector:@selector(compare:)];
    return [NSString stringWithFormat:@"<%@ %@>%@</%@>", name, [attributes componentsJoinedByString:@" "], [children componentsJoinedByString:@""], name];
}

static void printXMP(CFDataRef data, NSString *label)
{
    if (!data) {
        line([label stringByAppendingString:@" xmp nil"]);
        return;
    }
    NSError *error = nil;
    NSXMLDocument *document = [[NSXMLDocument alloc] initWithData:(__bridge NSData *)data options:0 error:&error];
    if (!document) {
        line([label stringByAppendingFormat:@" xmp unreadable %@", error]);
        return;
    }
    line([label stringByAppendingFormat:@" xmp %@", canonicalElement(document.rootElement)]);
}

static void printExactXMP(CFDataRef data, NSString *label)
{
    NSString *text = data ? [[NSString alloc] initWithData:(__bridge NSData *)data encoding:NSUTF8StringEncoding] : @"(nil)";
    line([label stringByAppendingFormat:@" exact %@", [text stringByReplacingOccurrencesOfString:@"\n" withString:@"\\n"]]);
}

static void setValue(CGMutableImageMetadataRef metadata, CGImageMetadataTagRef parent, NSString *path, id value, NSString *label)
{
    BOOL ok = CGImageMetadataSetValueWithPath(metadata, parent, (__bridge CFStringRef)path, (__bridge CFTypeRef)value);
    line([NSString stringWithFormat:@"%@ set %@ = %@ -> %d", label, path, value, ok]);
}

static void copyString(CGImageMetadataRef metadata, CGImageMetadataTagRef parent, NSString *path, NSString *label)
{
    CFStringRef copied = CGImageMetadataCopyStringValueWithPath(metadata, parent, (__bridge CFStringRef)path);
    line([NSString stringWithFormat:@"%@ string %@ = %@", label, path, copied ? (__bridge NSString *)copied : @"(nil)"]);
    if (copied)
        CFRelease(copied);
}

static void scenarioWriting(void)
{
    CGMutableImageMetadataRef metadata = CGImageMetadataCreateMutable();
    line([NSString stringWithFormat:@"typeid same %d", CFGetTypeID(metadata) == CGImageMetadataGetTypeID()]);
    printExactXMP(CGImageMetadataCreateXMPData(metadata, NULL), @"empty");
    setValue(metadata, NULL, @"tiff:Make", @"Acme", @"write");
    printExactXMP(CGImageMetadataCreateXMPData(metadata, NULL), @"single");
    setValue(metadata, NULL, @"exif:DateTimeOriginal", @"2020:01:02 03:04:05", @"write");
    setValue(metadata, NULL, @"exif:ISOSpeedRatings", @[@100, @"200"], @"write");
    setValue(metadata, NULL, @"exif:ISOSpeedRatings[2]", @400, @"write");
    setValue(metadata, NULL, @"exif:ISOSpeedRatings[9]", @500, @"write");
    setValue(metadata, NULL, @"exif:ISOSpeedRatings[0]", @50, @"write");
    setValue(metadata, NULL, @"tiff:XRes", @2.5, @"write");
    setValue(metadata, NULL, @"tiff:Orientation", @NO, @"write");
    setValue(metadata, NULL, @"foo:bar", @"x", @"write");
    setValue(metadata, NULL, @"Make", @"x", @"write");
    setValue(metadata, NULL, @"dc:subject", @[@"a", @"b"], @"write");
    setValue(metadata, NULL, @"dc:subject[1]", @"B", @"write");
    setValue(metadata, NULL, @"dc:subject[2]", @"c", @"write");
    setValue(metadata, NULL, @"dc:subject[5]", @"far", @"write");
    setValue(metadata, NULL, @"dc:subject", @"flat", @"write");
    enumerateLines(metadata, CFSTR("dc:subject"), NO, @"after-flat");
    setValue(metadata, NULL, @"dc:title[x-default]", @"Default", @"write");
    setValue(metadata, NULL, @"dc:title[de]", @"Titel", @"write");
    setValue(metadata, NULL, @"dc:title[en]", @"Title", @"write");
    setValue(metadata, NULL, @"dc:title[de]", @"Titel 2", @"write");
    setValue(metadata, NULL, @"exif:Flash.Fired", @"True", @"write");
    setValue(metadata, NULL, @"exif:Flash.Mode", @"auto", @"write");
    setValue(metadata, NULL, @"exif:Flash.Mode.Deep", @"x", @"write");
    setValue(metadata, NULL, @"exif:Mixed", @[@"s", @"3"], @"write");
    setValue(metadata, NULL, @"tiff:Software", @"a&b <c>", @"write");
    setValue(metadata, NULL, @"xmp:Rating", @"5", @"write");
    setValue(metadata, NULL, @"tiff:Artist", @"Art", @"write");
    setValue(metadata, NULL, @"tiff:Copyright", @"(c)", @"write");
    setValue(metadata, NULL, @"tiff:ImageDescription", @"Desc", @"write");
    setValue(metadata, NULL, @"tiff:DateTime", @"2001", @"write");
    setValue(metadata, NULL, @"exif:DateTimeDigitized", @"2003", @"write");
    setValue(metadata, NULL, @"exif:UserComment", @"Comment", @"write");
    setValue(metadata, NULL, @"aux:Lens", @"L", @"write");
    setValue(metadata, NULL, @"exif:Strobe", @{@"Mode": @"dict", @"Text": @"t"}, @"write");
    setValue(metadata, NULL, @"exif:Strobe", @"scalar", @"write");
    enumerateLines(metadata, CFSTR("exif:Strobe"), YES, @"after-scalar");
    setValue(metadata, NULL, @"Iptc4xmpExt:Thing", @"ext", @"write");
    setValue(metadata, NULL, @"xmpMM:DocumentID", @"doc", @"write");
    copyString(metadata, NULL, @"exif:DateTimeOriginal", @"read");
    copyString(metadata, NULL, @"dc:subject[1]", @"read");
    copyString(metadata, NULL, @"dc:subject[9]", @"read");
    copyString(metadata, NULL, @"dc:title", @"read");
    copyString(metadata, NULL, @"dc:title[de]", @"read");
    copyString(metadata, NULL, @"dc:title[fr]", @"read");
    copyString(metadata, NULL, @"exif:Flash.Mode", @"read");
    copyString(metadata, NULL, @"exif:Strobe.Mode", @"read");
    copyString(metadata, NULL, @"exif:Nope", @"read");
    copyString(metadata, NULL, @"tiff:XRes", @"read");
    copyString(metadata, NULL, @"tiff:Orientation", @"read");
    copyString(metadata, NULL, @"dc:title?xml:lang", @"read");
    enumerateLines(metadata, NULL, NO, @"top");
    enumerateLines(metadata, NULL, YES, @"deep");
    enumerateLines(metadata, CFSTR("exif:Flash"), YES, @"flash");
    enumerateLines(metadata, CFSTR("dc:subject"), NO, @"subject");
    printXMP(CGImageMetadataCreateXMPData(metadata, NULL), @"written");

    CGMutableImageMetadataRef copy = CGImageMetadataCreateMutableCopy(metadata);
    setValue(metadata, NULL, @"tiff:Make", @"Changed", @"copy");
    copyString(copy, NULL, @"tiff:Make", @"copy-independent");
    copyString(metadata, NULL, @"tiff:Make", @"copy-independent");

    CGImageMetadataTagRef flash = CGImageMetadataCopyTagWithPath(metadata, NULL, CFSTR("exif:Flash"));
    copyString(metadata, flash, @"Mode", @"parent-read");
    setValue(metadata, flash, @"Mode", @"parent-set", @"parent");
    copyString(metadata, NULL, @"exif:Flash.Mode", @"after-parent-set");
    if (flash)
        CFRelease(flash);
    CGImageMetadataTagRef made = CGImageMetadataTagCreate(CFSTR("http://ns.adobe.com/tiff/1.0/"), NULL, CFSTR("Artist"), kCGImageMetadataTypeString, CFSTR("Painter"));
    line([NSString stringWithFormat:@"created tag %@", made ? summary(made) : @"(nil)"]);
    line([NSString stringWithFormat:@"set tag -> %d", CGImageMetadataSetTagWithPath(metadata, NULL, CFSTR("tiff:Artist"), made)]);
    copyString(metadata, NULL, @"tiff:Artist", @"tag-set");
    if (made)
        CFRelease(made);

    line([NSString stringWithFormat:@"remove exif:DateTimeOriginal -> %d", CGImageMetadataRemoveTagWithPath(metadata, NULL, CFSTR("exif:DateTimeOriginal"))]);
    line([NSString stringWithFormat:@"remove missing -> %d", CGImageMetadataRemoveTagWithPath(metadata, NULL, CFSTR("dc:nothing"))]);
    CFArrayRef tags = CGImageMetadataCopyTags(metadata);
    line([NSString stringWithFormat:@"top count %ld", (long)CFArrayGetCount(tags)]);
    if (tags)
        CFRelease(tags);
}

static void scenarioRegistration(void)
{
    CGMutableImageMetadataRef metadata = CGImageMetadataCreateMutable();
    CFErrorRef error = NULL;
    BOOL first = CGImageMetadataRegisterNamespaceForPrefix(metadata, CFSTR("http://example.com/ns/"), CFSTR("ex"), &error);
    line([NSString stringWithFormat:@"register first %d error %@", first, error ? @"yes" : @"no"]);
    error = NULL;
    BOOL conflicting = CGImageMetadataRegisterNamespaceForPrefix(metadata, CFSTR("http://example.com/ns/"), CFSTR("other"), &error);
    line([NSString stringWithFormat:@"register conflicting %d code %ld domain %@", conflicting, error ? (long)CFErrorGetCode(error) : -1,
          error ? (__bridge_transfer NSString *)CFRetain(CFErrorGetDomain(error)) : @"(none)"]);
    if (error)
        CFRelease(error);
    error = NULL;
    line([NSString stringWithFormat:@"register same %d", CGImageMetadataRegisterNamespaceForPrefix(metadata, CFSTR("http://example.com/ns/"), CFSTR("ex"), &error)]);
    line([NSString stringWithFormat:@"register prefix reused %d", CGImageMetadataRegisterNamespaceForPrefix(metadata, CFSTR("http://example.com/two/"), CFSTR("ex"), NULL)]);
    setValue(metadata, NULL, @"ex:Thing", @"v", @"registered");
    printXMP(CGImageMetadataCreateXMPData(metadata, NULL), @"registered");
    line([NSString stringWithFormat:@"domain %@", (__bridge NSString *)kCFErrorDomainCGImageMetadata]);
}

static void scenarioParsing(void)
{
    NSString *document = @"<x:xmpmeta xmlns:x=\"adobe:ns:meta/\"><rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\">"
        "<rdf:Description rdf:about=\"\" xmlns:exif=\"http://ns.adobe.com/exif/1.0/\" xmlns:dc=\"http://purl.org/dc/elements/1.1/\""
        " xmlns:tiff=\"http://ns.adobe.com/tiff/1.0/\" xmlns:ex=\"http://example.com/ns/\" tiff:Make=\"AttrMake\">"
        "<dc:subject><rdf:Seq><rdf:li>one</rdf:li><rdf:li>two</rdf:li></rdf:Seq></dc:subject>"
        "<dc:creator><rdf:Bag><rdf:li>c</rdf:li></rdf:Bag></dc:creator>"
        "<dc:format><rdf:Seq><rdf:li>seq</rdf:li></rdf:Seq></dc:format>"
        "<dc:title><rdf:Alt><rdf:li xml:lang=\"x-default\">Default</rdf:li><rdf:li xml:lang=\"de\">Deutsch</rdf:li></rdf:Alt></dc:title>"
        "<exif:Flash rdf:parseType=\"Resource\"><exif:Fired>True</exif:Fired><exif:Mode>auto</exif:Mode></exif:Flash>"
        "<exif:Shape><rdf:Seq><rdf:li rdf:parseType=\"Resource\"><exif:W>3</exif:W></rdf:li></rdf:Seq></exif:Shape>"
        "<ex:Thing>A &amp; B</ex:Thing><tiff:Software>Soft</tiff:Software><tiff:DateTime>2001</tiff:DateTime><exif:DateTimeOriginal>2002</exif:DateTimeOriginal>"
        "<tiff:Artist>Painter</tiff:Artist><tiff:ImageDescription>Pic</tiff:ImageDescription>"
        "<exif:UserComment>Note</exif:UserComment><exif:DateTimeDigitized>2004</exif:DateTimeDigitized>"
        "</rdf:Description></rdf:RDF></x:xmpmeta>";
    CGImageMetadataRef metadata = CGImageMetadataCreateFromXMPData((__bridge CFDataRef)[document dataUsingEncoding:NSUTF8StringEncoding]);
    line([NSString stringWithFormat:@"parse %@", metadata ? @"ok" : @"nil"]);
    if (!metadata)
        return;
    enumerateLines(metadata, NULL, NO, @"parsed");
    enumerateLines(metadata, NULL, YES, @"parsed-deep");
    copyString(metadata, NULL, @"dc:title", @"parsed");
    copyString(metadata, NULL, @"dc:subject[1]", @"parsed");
    copyString(metadata, NULL, @"tiff:Make", @"parsed");
    printXMP(CGImageMetadataCreateXMPData(metadata, NULL), @"parsed");
    CFDataRef written = CGImageMetadataCreateXMPData(metadata, NULL);
    CGImageMetadataRef again = written ? CGImageMetadataCreateFromXMPData(written) : NULL;
    line([NSString stringWithFormat:@"round trip %@", again ? @"ok" : @"nil"]);
    if (again)
        enumerateLines(again, NULL, YES, @"round");
    NSString *packet = @"<?xpacket begin=\"\" id=\"W5M0MpCehiHzreSzNTczkc9d\"?><x:xmpmeta xmlns:x=\"adobe:ns:meta/\"><rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\"><rdf:Description rdf:about=\"\" xmlns:tiff=\"http://ns.adobe.com/tiff/1.0/\"><tiff:Make>P</tiff:Make></rdf:Description></rdf:RDF></x:xmpmeta><?xpacket end=\"w\"?>";
    CGImageMetadataRef packeted = CGImageMetadataCreateFromXMPData((__bridge CFDataRef)[packet dataUsingEncoding:NSUTF8StringEncoding]);
    line([NSString stringWithFormat:@"packet %@", packeted ? @"ok" : @"nil"]);
    if (packeted)
        enumerateLines(packeted, NULL, YES, @"packet");
    CGImageMetadataRef rootless = CGImageMetadataCreateFromXMPData((__bridge CFDataRef)[@"<rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\"/>" dataUsingEncoding:NSUTF8StringEncoding]);
    line([NSString stringWithFormat:@"rdf root %@", rootless ? @"ok" : @"nil"]);
    CGImageMetadataRef broken = CGImageMetadataCreateFromXMPData((__bridge CFDataRef)[@"<not xml" dataUsingEncoding:NSUTF8StringEncoding]);
    line([NSString stringWithFormat:@"broken %@", broken ? @"ok" : @"nil"]);
}

static void scenarioProperties(void)
{
    size_t count = sizeof RevenantMetadataPropertyPairs / sizeof RevenantMetadataPropertyPairs[0];
    for (size_t index = 0; index < count; index++) {
        NSString *dictionary = [NSString stringWithUTF8String:RevenantMetadataPropertyPairs[index][0]];
        NSString *key = [NSString stringWithUTF8String:RevenantMetadataPropertyPairs[index][1]];
        CGMutableImageMetadataRef metadata = CGImageMetadataCreateMutable();
        BOOL ok = CGImageMetadataSetValueMatchingImageProperty(metadata, (__bridge CFStringRef)dictionary, (__bridge CFStringRef)key, CFSTR("v"));
        CGImageMetadataTagRef tag = CGImageMetadataCopyTagMatchingImageProperty(metadata, (__bridge CFStringRef)dictionary, (__bridge CFStringRef)key);
        NSMutableArray *paths = [NSMutableArray array];
        CGImageMetadataEnumerateTagsUsingBlock(metadata, NULL, (__bridge CFDictionaryRef)@{(__bridge NSString *)kCGImageMetadataEnumerateRecursively: @YES}, ^bool(CFStringRef path, CGImageMetadataTagRef item) {
            [paths addObject:(__bridge NSString *)path];
            return true;
        });
        line([NSString stringWithFormat:@"property %@ %@ set=%d copy=%@ paths=%@", dictionary, key, ok,
              tag ? summary(tag) : @"nil", [paths componentsJoinedByString:@","]]);
        if (tag)
            CFRelease(tag);
        CFRelease(metadata);
    }
}

int main(void)
{
    @autoreleasepool {
        scenarioWriting();
        scenarioRegistration();
        scenarioParsing();
        scenarioProperties();
    }
    return 0;
}
