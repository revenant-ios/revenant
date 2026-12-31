#include "../revenant_impl.h"
#import <Foundation/Foundation.h>
#import <ImageIO/ImageIO.h>
#import "../RevenantCFRuntime.h"
#import "RevenantImageIOMetadata.h"

static NSString *const RevenantXMPMetaNamespace = @"adobe:ns:meta/";
static NSString *const RevenantRDFNamespace = @"http://www.w3.org/1999/02/22-rdf-syntax-ns#";
static NSString *const RevenantXMPToolkit = @"XMP Core 6.0.0";

static struct RevenantMetadataTagState *XMPTag(CFTypeRef tag)
{
    return RevenantMetadataTagStateOf(tag);
}

static NSString *XMPURI(CFTypeRef tag)
{
    return (__bridge NSString *)XMPTag(tag)->namespaceURI;
}

static NSString *XMPPrefix(CFTypeRef tag)
{
    return (__bridge NSString *)XMPTag(tag)->prefix;
}

static NSString *XMPName(CFTypeRef tag)
{
    return (__bridge NSString *)XMPTag(tag)->name;
}

static NSString *XMPString(CFTypeRef tag)
{
    return (__bridge NSString *)XMPTag(tag)->string;
}

static CGImageMetadataType XMPType(CFTypeRef tag)
{
    return XMPTag(tag)->type;
}

static NSArray *XMPChildren(CFTypeRef tag)
{
    return (__bridge NSArray *)XMPTag(tag)->children;
}

static NSArray *XMPQualifiers(CFTypeRef tag)
{
    return (__bridge NSArray *)XMPTag(tag)->qualifiers;
}

static CFIndex XMPCount(NSArray *list)
{
    return list ? CFArrayGetCount((__bridge CFArrayRef)list) : 0;
}

static CFTypeRef XMPItem(NSArray *list, CFIndex index)
{
    return CFArrayGetValueAtIndex((__bridge CFArrayRef)list, index);
}

static BOOL XMPIsImageIO(CFTypeRef tag)
{
    return [XMPURI(tag) isEqualToString:RevenantMetadataNamespaceImageIO];
}

static NSString *XMPLanguage(CFTypeRef item)
{
    NSArray *qualifiers = XMPQualifiers(item);
    for (CFIndex index = 0; index < XMPCount(qualifiers); index++) {
        CFTypeRef qualifier = XMPItem(qualifiers, index);
        if ([XMPURI(qualifier) isEqualToString:RevenantMetadataNamespaceXML] && [XMPName(qualifier) isEqualToString:@"lang"])
            return XMPString(qualifier);
    }
    return nil;
}

static void XMPCollectNamespaces(NSArray *tags, NSMutableArray<NSArray *> *declarations)
{
    for (CFIndex index = 0; index < XMPCount(tags); index++) {
        CFTypeRef tag = XMPItem(tags, index);
        if (XMPIsImageIO(tag))
            continue;
        BOOL known = NO;
        for (NSArray *pair in declarations) {
            if ([pair[0] isEqualToString:XMPURI(tag)]) {
                known = YES;
                break;
            }
        }
        if (!known)
            [declarations addObject:@[XMPURI(tag), XMPPrefix(tag)]];
        XMPCollectNamespaces(XMPChildren(tag), declarations);
    }
}

static void XMPAppendIndent(NSMutableString *out, NSUInteger depth)
{
    for (NSUInteger count = 0; count < depth * 3; count++)
        [out appendString:@" "];
}

static void XMPAppendEscaped(NSMutableString *out, NSString *text)
{
    for (NSUInteger index = 0; index < text.length; index++) {
        unichar character = [text characterAtIndex:index];
        switch (character) {
            case '&':
                [out appendString:@"&amp;"];
                break;
            case '<':
                [out appendString:@"&lt;"];
                break;
            case '>':
                [out appendString:@"&gt;"];
                break;
            default:
                [out appendFormat:@"%C", character];
                break;
        }
    }
}

static void XMPAppendItems(NSMutableString *out, NSArray *items, NSUInteger depth, BOOL alternate);

typedef NS_ENUM(int, RevenantXMPShape) {
    RevenantXMPShapeText,
    RevenantXMPShapeSequence,
    RevenantXMPShapeAlternate,
};

struct RevenantXMPRename {
    const char *fromPrefix;
    const char *fromName;
    const char *toPrefix;
    const char *toName;
    RevenantXMPShape shape;
};

static const struct RevenantXMPRename RevenantXMPSerializeRenames[] = {
    {"tiff", "Software", "xmp", "CreatorTool", RevenantXMPShapeText},
    {"tiff", "DateTime", "xmp", "ModifyDate", RevenantXMPShapeText},
    {"exif", "DateTimeDigitized", "xmp", "CreateDate", RevenantXMPShapeText},
    {"tiff", "Copyright", "dc", "rights", RevenantXMPShapeText},
    {"tiff", "Artist", "dc", "creator", RevenantXMPShapeSequence},
    {"tiff", "ImageDescription", "dc", "description", RevenantXMPShapeAlternate},
};

static const struct RevenantXMPRename RevenantXMPParseRenames[] = {
    {"tiff", "Software", "xmp", "CreatorTool", RevenantXMPShapeText},
    {"tiff", "DateTime", "xmp", "ModifyDate", RevenantXMPShapeText},
    {"exif", "DateTimeOriginal", "photoshop", "DateCreated", RevenantXMPShapeText},
    {"exif", "DateTimeDigitized", "xmp", "CreateDate", RevenantXMPShapeText},
    {"tiff", "Copyright", "dc", "rights", RevenantXMPShapeText},
    {"tiff", "Artist", "dc", "creator", RevenantXMPShapeSequence},
    {"tiff", "ImageDescription", "dc", "description", RevenantXMPShapeAlternate},
    {"exif", "UserComment", "exif", "UserComment", RevenantXMPShapeAlternate},
};

static NSString *CStringValue(const char *text)
{
    return [NSString stringWithUTF8String:text];
}

static NSString *XMPNamespaceOfPrefix(const char *prefix)
{
    return [[RevenantMetadataRegistry standardRegistry] namespaceForPrefix:CStringValue(prefix)];
}

static const struct RevenantXMPRename *XMPRenameFrom(const struct RevenantXMPRename *table, size_t count, NSString *uri, NSString *local)
{
    for (size_t index = 0; index < count; index++) {
        const struct RevenantXMPRename *rename = &table[index];
        if ([uri isEqualToString:XMPNamespaceOfPrefix(rename->fromPrefix)] && [local isEqualToString:CStringValue(rename->fromName)])
            return rename;
    }
    return NULL;
}

static CFTypeRef XMPEffectiveTag(CFTypeRef tag)
{
    const struct RevenantXMPRename *rename = XMPRenameFrom(RevenantXMPSerializeRenames, sizeof RevenantXMPSerializeRenames / sizeof RevenantXMPSerializeRenames[0], XMPURI(tag), XMPName(tag));
    if (!rename)
        return (CFTypeRef)CFRetain(tag);
    NSString *uri = XMPNamespaceOfPrefix(rename->toPrefix);
    NSString *prefix = CStringValue(rename->toPrefix);
    NSString *name = CStringValue(rename->toName);
    if (XMPType(tag) != kCGImageMetadataTypeString || rename->shape == RevenantXMPShapeText)
        return RevenantMetadataTagNew(uri, prefix, name, XMPType(tag), XMPString(tag), XMPChildren(tag), XMPQualifiers(tag));
    NSArray *qualifiers = nil;
    CGImageMetadataType type = kCGImageMetadataTypeArrayOrdered;
    if (rename->shape == RevenantXMPShapeAlternate) {
        CFTypeRef language = RevenantMetadataTagNew(RevenantMetadataNamespaceXML, @"xml", @"lang", kCGImageMetadataTypeString, @"x-default", nil, nil);
        qualifiers = @[(__bridge id)language];
        CFRelease(language);
        type = kCGImageMetadataTypeAlternateText;
    }
    CFTypeRef item = RevenantMetadataTagNew(uri, prefix, @"[0]", kCGImageMetadataTypeString, XMPString(tag), nil, qualifiers);
    NSArray *items = @[(__bridge id)item];
    CFRelease(item);
    return RevenantMetadataTagNew(uri, prefix, name, type, nil, items, nil);
}

static void XMPAppendTagBody(NSMutableString *out, CFTypeRef tag, NSUInteger depth);

static void XMPAppendTag(NSMutableString *out, CFTypeRef original, NSUInteger depth)
{
    CFTypeRef tag = XMPEffectiveTag(original);
    XMPAppendTagBody(out, tag, depth);
    CFRelease(tag);
}

static void XMPAppendTagBody(NSMutableString *out, CFTypeRef tag, NSUInteger depth)
{
    NSString *qualified = [NSString stringWithFormat:@"%@:%@", XMPPrefix(tag), XMPName(tag)];
    CGImageMetadataType type = XMPType(tag);
    XMPAppendIndent(out, depth);
    if (type == kCGImageMetadataTypeStructure) {
        if (XMPCount(XMPChildren(tag)) == 0) {
            [out appendFormat:@"<%@ rdf:parseType=\"Resource\"/>\n", qualified];
            return;
        }
        [out appendFormat:@"<%@ rdf:parseType=\"Resource\">\n", qualified];
        for (CFIndex index = 0; index < XMPCount(XMPChildren(tag)); index++)
            XMPAppendTag(out, XMPItem(XMPChildren(tag), index), depth + 1);
        XMPAppendIndent(out, depth);
        [out appendFormat:@"</%@>\n", qualified];
        return;
    }
    if (type == kCGImageMetadataTypeArrayOrdered || type == kCGImageMetadataTypeArrayUnordered || type == kCGImageMetadataTypeAlternateArray
        || type == kCGImageMetadataTypeAlternateText) {
        NSString *container = type == kCGImageMetadataTypeArrayOrdered ? @"rdf:Seq"
            : type == kCGImageMetadataTypeArrayUnordered ? @"rdf:Bag" : @"rdf:Alt";
        BOOL alternate = type == kCGImageMetadataTypeAlternateText || type == kCGImageMetadataTypeAlternateArray;
        [out appendFormat:@"<%@>\n", qualified];
        XMPAppendIndent(out, depth + 1);
        if (XMPCount(XMPChildren(tag)) == 0) {
            [out appendFormat:@"<%@/>\n", container];
        } else {
            [out appendFormat:@"<%@>\n", container];
            XMPAppendItems(out, XMPChildren(tag), depth + 2, alternate);
            XMPAppendIndent(out, depth + 1);
            [out appendFormat:@"</%@>\n", container];
        }
        XMPAppendIndent(out, depth);
        [out appendFormat:@"</%@>\n", qualified];
        return;
    }
    [out appendFormat:@"<%@>", qualified];
    XMPAppendEscaped(out, XMPString(tag) ?: @"");
    [out appendFormat:@"</%@>\n", qualified];
}

static void XMPAppendItems(NSMutableString *out, NSArray *items, NSUInteger depth, BOOL alternate)
{
    for (CFIndex index = 0; index < XMPCount(items); index++) {
        CFTypeRef item = XMPItem(items, index);
        XMPAppendIndent(out, depth);
        NSString *language = alternate ? XMPLanguage(item) : nil;
        NSString *open = language ? [NSString stringWithFormat:@"<rdf:li xml:lang=\"%@\"", language] : @"<rdf:li";
        if (XMPType(item) == kCGImageMetadataTypeStructure) {
            [out appendFormat:@"%@ rdf:parseType=\"Resource\">\n", open];
            for (CFIndex field = 0; field < XMPCount(XMPChildren(item)); field++)
                XMPAppendTag(out, XMPItem(XMPChildren(item), field), depth + 1);
            XMPAppendIndent(out, depth);
            [out appendString:@"</rdf:li>\n"];
            continue;
        }
        [out appendFormat:@"%@>", open];
        XMPAppendEscaped(out, XMPString(item) ?: @"");
        [out appendString:@"</rdf:li>\n"];
    }
}

NSData *RevenantMetadataSerializeXMP(NSArray *tags)
{
    NSMutableArray<NSArray *> *declarations = [NSMutableArray array];
    XMPCollectNamespaces(tags, declarations);
    NSMutableString *body = [NSMutableString string];
    for (CFIndex index = 0; index < XMPCount(tags); index++) {
        CFTypeRef tag = XMPItem(tags, index);
        if (!XMPIsImageIO(tag))
            XMPAppendTag(body, tag, 3);
    }
    if (body.length == 0)
        return nil;
    NSMutableString *out = [NSMutableString string];
    [out appendFormat:@"<x:xmpmeta xmlns:x=\"%@\" x:xmptk=\"%@\">\n", RevenantXMPMetaNamespace, RevenantXMPToolkit];
    [out appendFormat:@"   <rdf:RDF xmlns:rdf=\"%@\">\n", RevenantRDFNamespace];
    [out appendString:@"      <rdf:Description rdf:about=\"\""];
    for (NSArray *pair in declarations)
        [out appendFormat:@"\n            xmlns:%@=\"%@\"", pair[1], pair[0]];
    [out appendString:@">\n"];
    [out appendString:body];
    [out appendString:@"      </rdf:Description>\n"];
    [out appendString:@"   </rdf:RDF>\n"];
    [out appendString:@"</x:xmpmeta>\n"];
    return [out dataUsingEncoding:NSUTF8StringEncoding];
}

@interface RevenantXMPElement : NSObject
@property (nonatomic, copy) NSString *uri;
@property (nonatomic, copy) NSString *local;
@property (nonatomic, copy) NSString *prefix;
@property (nonatomic, strong) NSMutableArray<RevenantXMPElement *> *children;
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *attributes;
@property (nonatomic, strong) NSMutableString *text;
@end

@implementation RevenantXMPElement
@synthesize uri = _uri;
@synthesize local = _local;
@synthesize prefix = _prefix;
@synthesize children = _children;
@synthesize attributes = _attributes;
@synthesize text = _text;

@end

@interface RevenantXMPParser : NSObject <NSXMLParserDelegate>
@property (nonatomic, readonly) RevenantXMPElement *root;
@property (nonatomic, readonly) BOOL failed;
@end

@implementation RevenantXMPParser {
    NSMutableArray<RevenantXMPElement *> *_stack;
    NSMutableArray<NSDictionary *> *_scopes;
    NSMutableDictionary *_pending;
}

@synthesize root = _root;
@synthesize failed = _failed;

- (instancetype)init
{
    if ((self = [super init])) {
        _stack = [NSMutableArray array];
        _scopes = [NSMutableArray array];
        _pending = [NSMutableDictionary dictionary];
    }
    return self;
}

- (void)parser:(NSXMLParser *)parser didStartMappingPrefix:(NSString *)prefix toURI:(NSString *)namespaceURI
{
    _pending[prefix] = namespaceURI;
}

- (void)parser:(NSXMLParser *)parser didStartElement:(NSString *)elementName namespaceURI:(NSString *)namespaceURI qualifiedName:(NSString *)qName attributes:(NSDictionary<NSString *, NSString *> *)attributeDict
{
    NSMutableDictionary *scope = [_scopes.lastObject mutableCopy] ?: [NSMutableDictionary dictionary];
    [scope addEntriesFromDictionary:_pending];
    [_pending removeAllObjects];
    [_scopes addObject:scope];

    RevenantXMPElement *element = [[RevenantXMPElement alloc] init];
    element.uri = namespaceURI;
    element.local = elementName;
    NSRange colon = [qName rangeOfString:@":"];
    element.prefix = colon.location == NSNotFound ? @"" : [qName substringToIndex:colon.location];
    element.children = [NSMutableArray array];
    element.attributes = [NSMutableArray array];
    element.text = [NSMutableString string];
    [attributeDict enumerateKeysAndObjectsUsingBlock:^(NSString *name, NSString *value, BOOL *stop) {
        if ([name hasPrefix:@"xmlns"])
            return;
        NSRange separator = [name rangeOfString:@":"];
        NSString *attributePrefix = separator.location == NSNotFound ? nil : [name substringToIndex:separator.location];
        NSString *local = separator.location == NSNotFound ? name : [name substringFromIndex:separator.location + 1];
        NSString *uri = attributePrefix ? (([attributePrefix isEqualToString:@"xml"]) ? RevenantMetadataNamespaceXML : scope[attributePrefix]) : nil;
        [element.attributes addObject:@{@"uri": uri ?: @"", @"local": local, @"prefix": attributePrefix ?: @"", @"value": value}];
    }];
    if (_stack.count == 0)
        _root = element;
    else
        [_stack.lastObject.children addObject:element];
    [_stack addObject:element];
}

- (void)parser:(NSXMLParser *)parser didEndElement:(NSString *)elementName namespaceURI:(NSString *)namespaceURI qualifiedName:(NSString *)qName
{
    [_stack removeLastObject];
    [_scopes removeLastObject];
}

- (void)parser:(NSXMLParser *)parser foundCharacters:(NSString *)string
{
    [_stack.lastObject.text appendString:string];
}

- (void)parser:(NSXMLParser *)parser parseErrorOccurred:(NSError *)parseError
{
    _failed = YES;
}

@end

static NSString *XMLAttribute(RevenantXMPElement *element, NSString *uri, NSString *local)
{
    for (NSDictionary *attribute in element.attributes) {
        if ([attribute[@"uri"] isEqualToString:uri] && [attribute[@"local"] isEqualToString:local])
            return attribute[@"value"];
    }
    return nil;
}

static RevenantXMPElement *XMLChild(RevenantXMPElement *element, NSString *uri, NSString *local)
{
    for (RevenantXMPElement *child in element.children) {
        if ([child.uri isEqualToString:uri] && [child.local isEqualToString:local])
            return child;
    }
    return nil;
}

static BOOL XMLIsProperty(NSDictionary *attribute)
{
    NSString *uri = attribute[@"uri"];
    return uri.length && ![uri isEqualToString:RevenantRDFNamespace] && ![uri isEqualToString:RevenantMetadataNamespaceXML];
}

@interface RevenantXMPBuilder : NSObject
@property (nonatomic, strong) RevenantMetadataRegistry *registry;
@end

@implementation RevenantXMPBuilder
@synthesize registry = _registry;


- (NSString *)prefixForURI:(NSString *)uri xmlPrefix:(NSString *)xmlPrefix
{
    if (![self.registry prefixForNamespace:uri] && xmlPrefix.length && ![self.registry namespaceForPrefix:xmlPrefix])
        self.registry = [self.registry registryByRegistering:uri prefix:xmlPrefix];
    return [self.registry prefixForNamespace:uri];
}

- (CFTypeRef)propertyNamed:(RevenantXMPElement *)element
{
    const struct RevenantXMPRename *rename = XMPRenameFrom(RevenantXMPParseRenames, sizeof RevenantXMPParseRenames / sizeof RevenantXMPParseRenames[0], element.uri, element.local);
    if (rename && element.children.count == 0 && !XMLAttribute(element, RevenantRDFNamespace, @"parseType"))
        return [self renamedText:element rename:rename];
    NSString *prefix = [self prefixForURI:element.uri xmlPrefix:element.prefix];
    if (!prefix)
        return NULL;
    NSString *parseType = XMLAttribute(element, RevenantRDFNamespace, @"parseType");
    RevenantXMPElement *seq = XMLChild(element, RevenantRDFNamespace, @"Seq");
    RevenantXMPElement *bag = XMLChild(element, RevenantRDFNamespace, @"Bag");
    RevenantXMPElement *alt = XMLChild(element, RevenantRDFNamespace, @"Alt");
    RevenantXMPElement *container = seq ?: bag ?: alt;
    if (container && !parseType) {
        CGImageMetadataType type = container == seq ? kCGImageMetadataTypeArrayOrdered
            : container == bag ? kCGImageMetadataTypeArrayUnordered : kCGImageMetadataTypeAlternateText;
        if ([element.uri isEqualToString:@"http://purl.org/dc/elements/1.1/"] && [element.local isEqualToString:@"subject"])
            type = kCGImageMetadataTypeArrayUnordered;
        CFMutableArrayRef items = CFArrayCreateMutable(kCFAllocatorDefault, 0, &kCFTypeArrayCallBacks);
        for (RevenantXMPElement *item in container.children) {
            if (![item.uri isEqualToString:RevenantRDFNamespace] || ![item.local isEqualToString:@"li"])
                continue;
            NSString *index = [NSString stringWithFormat:@"[%ld]", (long)CFArrayGetCount(items)];
            NSString *language = XMLAttribute(item, RevenantMetadataNamespaceXML, @"lang");
            NSArray *qualifiers = nil;
            if (language) {
                CFTypeRef qualifier = RevenantMetadataTagNew(RevenantMetadataNamespaceXML, @"xml", @"lang", kCGImageMetadataTypeString, language, nil, nil);
                qualifiers = @[(__bridge id)qualifier];
                CFRelease(qualifier);
            }
            CFTypeRef node = NULL;
            if (item.children.count) {
                node = [self structureNamed:index uri:element.uri prefix:prefix children:item.children];
            } else {
                node = RevenantMetadataTagNew(element.uri, prefix, index, kCGImageMetadataTypeString, item.text, nil, qualifiers);
            }
            CFArrayAppendValue(items, node);
            CFRelease(node);
        }
        NSArray *list = (__bridge_transfer NSArray *)items;
        return RevenantMetadataTagNew(element.uri, prefix, element.local, type, nil, list, nil);
    }
    if (parseType || element.children.count) {
        return [self structureNamed:element.local uri:element.uri prefix:prefix children:element.children];
    }
    return RevenantMetadataTagNew(element.uri, prefix, element.local, kCGImageMetadataTypeString, element.text, nil, nil);
}

- (CFTypeRef)renamedText:(RevenantXMPElement *)element rename:(const struct RevenantXMPRename *)rename
{
    NSString *uri = XMPNamespaceOfPrefix(rename->toPrefix);
    NSString *prefix = [self prefixForURI:uri xmlPrefix:CStringValue(rename->toPrefix)];
    NSString *name = CStringValue(rename->toName);
    NSString *text = element.text;
    if (rename->shape == RevenantXMPShapeText)
        return RevenantMetadataTagNew(uri, prefix, name, kCGImageMetadataTypeString, text, nil, nil);
    NSArray *qualifiers = nil;
    CGImageMetadataType type = kCGImageMetadataTypeArrayOrdered;
    if (rename->shape == RevenantXMPShapeAlternate) {
        CFTypeRef language = RevenantMetadataTagNew(RevenantMetadataNamespaceXML, @"xml", @"lang", kCGImageMetadataTypeString, @"x-default", nil, nil);
        qualifiers = @[(__bridge id)language];
        CFRelease(language);
        type = kCGImageMetadataTypeAlternateText;
    }
    CFTypeRef item = RevenantMetadataTagNew(uri, prefix, @"[0]", kCGImageMetadataTypeString, text, nil, qualifiers);
    NSArray *items = @[(__bridge id)item];
    CFRelease(item);
    return RevenantMetadataTagNew(uri, prefix, name, type, nil, items, nil);
}

- (CFTypeRef)structureNamed:(NSString *)name uri:(NSString *)uri prefix:(NSString *)prefix children:(NSArray<RevenantXMPElement *> *)children
{
    CFMutableArrayRef fields = CFArrayCreateMutable(kCFAllocatorDefault, 0, &kCFTypeArrayCallBacks);
    for (RevenantXMPElement *child in children) {
        if (![child.uri length])
            continue;
        CFTypeRef field = [self propertyNamed:child];
        if (field) {
            CFArrayAppendValue(fields, field);
            CFRelease(field);
        }
    }
    NSArray *list = (__bridge_transfer NSArray *)fields;
    return RevenantMetadataTagNew(uri, prefix, name, kCGImageMetadataTypeStructure, nil, list, nil);
}

@end

static BOOL RevenantXMPHasTag(CFArrayRef tags, CFTypeRef tag)
{
    CFIndex count = CFArrayGetCount(tags);
    for (CFIndex index = 0; index < count; index++) {
        CFTypeRef existing = CFArrayGetValueAtIndex(tags, index);
        if ([XMPURI(existing) isEqualToString:XMPURI(tag)] && [XMPName(existing) isEqualToString:XMPName(tag)])
            return YES;
    }
    return NO;
}

static NSData *RevenantXMPDocument(NSData *packet)
{
    NSString *text = [[NSString alloc] initWithData:packet encoding:NSUTF8StringEncoding];
    if (!text)
        return packet;
    NSRange start = [text rangeOfString:@"<x:xmpmeta"];
    NSRange end = [text rangeOfString:@"</x:xmpmeta>"];
    if (start.location == NSNotFound || end.location == NSNotFound || end.location < start.location)
        return packet;
    NSString *document = [text substringWithRange:NSMakeRange(start.location, NSMaxRange(end) - start.location)];
    return [document dataUsingEncoding:NSUTF8StringEncoding];
}

CFTypeRef RevenantMetadataParseXMP(NSData *packet)
{
    RevenantXMPParser *parser = [[RevenantXMPParser alloc] init];
    NSData *data = RevenantXMPDocument(packet);
    NSXMLParser *xml = [[NSXMLParser alloc] initWithData:data];
    xml.shouldProcessNamespaces = YES;
    xml.shouldReportNamespacePrefixes = YES;
    xml.shouldResolveExternalEntities = NO;
    xml.delegate = parser;
    if (![xml parse] || parser.failed || !parser.root)
        return NULL;
    RevenantXMPElement *root = parser.root;
    if (![root.uri isEqualToString:RevenantXMPMetaNamespace] || ![root.local isEqualToString:@"xmpmeta"])
        return NULL;

    RevenantXMPBuilder *builder = [[RevenantXMPBuilder alloc] init];
    builder.registry = [RevenantMetadataRegistry standardRegistry];
    CFMutableArrayRef tags = CFArrayCreateMutable(kCFAllocatorDefault, 0, &kCFTypeArrayCallBacks);
    for (RevenantXMPElement *rdf in root.children) {
        if (![rdf.uri isEqualToString:RevenantRDFNamespace] || ![rdf.local isEqualToString:@"RDF"])
            continue;
        for (RevenantXMPElement *description in rdf.children) {
            if (![description.uri isEqualToString:RevenantRDFNamespace] || ![description.local isEqualToString:@"Description"])
                continue;
            for (NSDictionary *attribute in description.attributes) {
                if (!XMLIsProperty(attribute))
                    continue;
                NSString *prefix = [builder prefixForURI:attribute[@"uri"] xmlPrefix:attribute[@"prefix"]];
                if (!prefix)
                    continue;
                CFTypeRef tag = RevenantMetadataTagNew(attribute[@"uri"], prefix, attribute[@"local"], kCGImageMetadataTypeString, attribute[@"value"], nil, nil);
                CFArrayAppendValue(tags, tag);
                CFRelease(tag);
            }
            for (RevenantXMPElement *property in description.children) {
                CFTypeRef tag = [builder propertyNamed:property];
                if (!tag)
                    continue;
                if (!RevenantXMPHasTag(tags, tag))
                    CFArrayAppendValue(tags, tag);
                CFRelease(tag);
            }
        }
    }
    CFTypeRef hasXMP = RevenantMetadataTagNew(RevenantMetadataNamespaceImageIO, @"iio", @"hasXMP", kCGImageMetadataTypeString, @"True", nil, nil);
    CFArrayAppendValue(tags, hasXMP);
    CFRelease(hasXMP);
    NSArray *list = (__bridge_transfer NSArray *)tags;
    return RevenantMetadataNew(list, builder.registry);
}

CFDataRef BACKPORT_IMPL(CGImageMetadataCreateXMPData)(CGImageMetadataRef metadata, CFDictionaryRef options)
{
    NSData *data = RevenantMetadataSerializeXMP(RevenantMetadataTagsOf(metadata));
    return data ? (CFDataRef)CFBridgingRetain(data) : NULL;
}

CGImageMetadataRef BACKPORT_IMPL(CGImageMetadataCreateFromXMPData)(CFDataRef data)
{
    return (CGImageMetadataRef)RevenantMetadataParseXMP((__bridge NSData *)data);
}
