#include "../revenant_impl.h"
#import <Foundation/Foundation.h>
#import <ImageIO/ImageIO.h>
#import <dispatch/dispatch.h>
#include <string.h>
#import "../RevenantCFRuntime.h"
#import "RevenantImageIOMetadata.h"
#import "ImageIOMetadataBridge7.h"

extern const CFStringRef BACKPORT_IMPL(kCGImageMetadataEnumerateRecursively);

const CFStringRef BACKPORT_IMPL(kCFErrorDomainCGImageMetadata) = CFSTR("kCFErrorDomainCGImageMetadata");

NSString *const RevenantMetadataNamespaceXML = @"http://www.w3.org/XML/1998/namespace";
NSString *const RevenantMetadataNamespaceImageIO = @"http://ns.apple.com/ImageIO/1.0/";

typedef NS_ENUM(int, RevenantMetadataStepKind) {
    RevenantMetadataStepName,
    RevenantMetadataStepIndex,
    RevenantMetadataStepLanguage,
    RevenantMetadataStepQualifier,
};

@interface RevenantMetadataStep : NSObject
@property (nonatomic) RevenantMetadataStepKind kind;
@property (nonatomic, copy) NSString *prefix;
@property (nonatomic, copy) NSString *name;
@property (nonatomic) NSUInteger index;
@end

@implementation RevenantMetadataStep
@synthesize kind = _kind;
@synthesize prefix = _prefix;
@synthesize name = _name;
@synthesize index = _index;

@end

@implementation RevenantMetadataRegistry
@synthesize prefixByNamespace = _prefixByNamespace;
@synthesize namespaceByPrefix = _namespaceByPrefix;


+ (instancetype)standardRegistry
{
    static RevenantMetadataRegistry *registry;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        registry = [[self alloc] initWithPrefixByNamespace:@{
            @"http://ns.adobe.com/exif/1.0/": @"exif",
            @"http://ns.adobe.com/exif/1.0/aux/": @"aux",
            @"http://cipa.jp/exif/1.0/": @"exifEX",
            @"http://purl.org/dc/elements/1.1/": @"dc",
            @"http://iptc.org/std/Iptc4xmpCore/1.0/xmlns/": @"Iptc4xmpCore",
            @"http://iptc.org/std/Iptc4xmpExt/2008-02-29/": @"Iptc4xmpExt",
            @"http://ns.adobe.com/photoshop/1.0/": @"photoshop",
            @"http://ns.adobe.com/tiff/1.0/": @"tiff",
            @"http://ns.adobe.com/xap/1.0/": @"xmp",
            @"http://ns.adobe.com/xap/1.0/rights/": @"xmpRights",
        }];
    });
    return registry;
}

- (instancetype)initWithPrefixByNamespace:(NSDictionary<NSString *, NSString *> *)prefixByNamespace
{
    if ((self = [super init])) {
        _prefixByNamespace = [prefixByNamespace copy];
        NSMutableDictionary *byPrefix = [NSMutableDictionary dictionaryWithCapacity:prefixByNamespace.count];
        [prefixByNamespace enumerateKeysAndObjectsUsingBlock:^(NSString *uri, NSString *prefix, BOOL *stop) {
            byPrefix[prefix] = uri;
        }];
        _namespaceByPrefix = byPrefix;
    }
    return self;
}

- (NSString *)prefixForNamespace:(NSString *)uri
{
    return uri ? _prefixByNamespace[uri] : nil;
}

- (NSString *)namespaceForPrefix:(NSString *)prefix
{
    return prefix ? _namespaceByPrefix[prefix] : nil;
}

- (RevenantMetadataRegistry *)registryByRegistering:(NSString *)uri prefix:(NSString *)prefix
{
    NSMutableDictionary *map = [_prefixByNamespace mutableCopy];
    for (NSString *other in [_prefixByNamespace allKeys]) {
        if ([map[other] isEqualToString:prefix] && ![other isEqualToString:uri])
            [map removeObjectForKey:other];
    }
    map[uri] = prefix;
    return [[RevenantMetadataRegistry alloc] initWithPrefixByNamespace:map];
}

@end

static CFTypeRef RetainedRef(id object)
{
    return object ? CFBridgingRetain(object) : NULL;
}

static void ReleaseRef(CFTypeRef *slot)
{
    if (*slot) {
        CFRelease(*slot);
        *slot = NULL;
    }
}

static void TagFinalize(CFTypeRef cf)
{
    struct RevenantMetadataTagState *state = RevenantMetadataTagStateOf(cf);
    ReleaseRef(&state->namespaceURI);
    ReleaseRef(&state->prefix);
    ReleaseRef(&state->name);
    ReleaseRef(&state->string);
    ReleaseRef(&state->children);
    ReleaseRef(&state->qualifiers);
}

static void MetadataFinalize(CFTypeRef cf)
{
    struct RevenantMetadataState *state = RevenantMetadataStateOf(cf);
    ReleaseRef(&state->tags);
    ReleaseRef(&state->registry);
}

struct RevenantMetadataTagState *RevenantMetadataTagStateOf(CFTypeRef tag)
{
    return (struct RevenantMetadataTagState *)((uint8_t *)tag + sizeof(RevenantCFRuntimeBase));
}

struct RevenantMetadataState *RevenantMetadataStateOf(CFTypeRef metadata)
{
    return (struct RevenantMetadataState *)((uint8_t *)metadata + sizeof(RevenantCFRuntimeBase));
}

CFTypeID RevenantMetadataTagTypeID(void)
{
    static CFTypeID typeID;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        static const RevenantCFRuntimeClass tagClass = {
            .version = 0,
            .className = "CGImageMetadataTag",
            .finalize = TagFinalize,
        };
        typeID = _CFRuntimeRegisterClass(&tagClass);
    });
    return typeID;
}

static CFTypeID MetadataTypeID(void)
{
    static CFTypeID typeID;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        static const RevenantCFRuntimeClass metadataClass = {
            .version = 0,
            .className = "CGImageMetadata",
            .finalize = MetadataFinalize,
        };
        typeID = _CFRuntimeRegisterClass(&metadataClass);
    });
    return typeID;
}

CFTypeRef RevenantMetadataTagNew(NSString *uri, NSString *prefix, NSString *name, CGImageMetadataType type, NSString *string, NSArray *children, NSArray *qualifiers)
{
    CFTypeRef tag = _CFRuntimeCreateInstance(kCFAllocatorDefault, RevenantMetadataTagTypeID(), sizeof(struct RevenantMetadataTagState), NULL);
    struct RevenantMetadataTagState *state = RevenantMetadataTagStateOf(tag);
    state->namespaceURI = RetainedRef(uri);
    state->prefix = RetainedRef(prefix);
    state->name = RetainedRef(name);
    state->type = type;
    state->string = RetainedRef(string);
    state->children = RetainedRef(children);
    state->qualifiers = RetainedRef(qualifiers);
    return tag;
}

CFTypeRef RevenantMetadataNew(NSArray *tags, RevenantMetadataRegistry *registry)
{
    CFTypeRef metadata = _CFRuntimeCreateInstance(kCFAllocatorDefault, MetadataTypeID(), sizeof(struct RevenantMetadataState), NULL);
    struct RevenantMetadataState *state = RevenantMetadataStateOf(metadata);
    state->tags = RetainedRef(tags ? tags : @[]);
    state->registry = RetainedRef(registry);
    return metadata;
}

NSArray *RevenantMetadataTagsOf(CFTypeRef metadata)
{
    return (__bridge NSArray *)RevenantMetadataStateOf(metadata)->tags;
}

RevenantMetadataRegistry *RevenantMetadataRegistryOf(CFTypeRef metadata)
{
    return (__bridge RevenantMetadataRegistry *)RevenantMetadataStateOf(metadata)->registry;
}

static NSString *TagURI(CFTypeRef tag)
{
    return (__bridge NSString *)RevenantMetadataTagStateOf(tag)->namespaceURI;
}

static NSString *TagPrefix(CFTypeRef tag)
{
    return (__bridge NSString *)RevenantMetadataTagStateOf(tag)->prefix;
}

static NSString *TagName(CFTypeRef tag)
{
    return (__bridge NSString *)RevenantMetadataTagStateOf(tag)->name;
}

static NSString *TagString(CFTypeRef tag)
{
    return (__bridge NSString *)RevenantMetadataTagStateOf(tag)->string;
}

static CGImageMetadataType TagType(CFTypeRef tag)
{
    return RevenantMetadataTagStateOf(tag)->type;
}

static NSArray *TagChildren(CFTypeRef tag)
{
    return (__bridge NSArray *)RevenantMetadataTagStateOf(tag)->children;
}

static NSArray *TagQualifiers(CFTypeRef tag)
{
    return (__bridge NSArray *)RevenantMetadataTagStateOf(tag)->qualifiers;
}

static BOOL IsContainerType(CGImageMetadataType type)
{
    return type == kCGImageMetadataTypeArrayUnordered || type == kCGImageMetadataTypeArrayOrdered || type == kCGImageMetadataTypeAlternateArray
        || type == kCGImageMetadataTypeAlternateText || type == kCGImageMetadataTypeStructure;
}

static CFIndex ListCount(NSArray *list)
{
    return list ? CFArrayGetCount((__bridge CFArrayRef)list) : 0;
}

static CFTypeRef ItemAt(NSArray *list, CFIndex index)
{
    return CFArrayGetValueAtIndex((__bridge CFArrayRef)list, index);
}

static NSArray *ListCopy(NSArray *list)
{
    return list ? [list copy] : @[];
}

static NSArray *ListWithItem(NSArray *list, CFIndex index, CFTypeRef item)
{
    CFMutableArrayRef copy = list ? CFArrayCreateMutableCopy(kCFAllocatorDefault, 0, (__bridge CFArrayRef)list)
                                  : CFArrayCreateMutable(kCFAllocatorDefault, 0, &kCFTypeArrayCallBacks);
    if (index < 0 || index >= CFArrayGetCount(copy))
        CFArrayAppendValue(copy, item);
    else
        CFArraySetValueAtIndex(copy, index, item);
    return (__bridge_transfer NSArray *)copy;
}

static NSArray *ListWithoutItem(NSArray *list, CFIndex index)
{
    CFMutableArrayRef copy = CFArrayCreateMutableCopy(kCFAllocatorDefault, 0, (__bridge CFArrayRef)list);
    CFArrayRemoveValueAtIndex(copy, index);
    return (__bridge_transfer NSArray *)copy;
}

static CFIndex IndexOfName(NSArray *children, NSString *uri, NSString *name)
{
    CFIndex count = ListCount(children);
    for (CFIndex index = 0; index < count; index++) {
        CFTypeRef child = ItemAt(children, index);
        if ([TagURI(child) isEqualToString:uri] && [TagName(child) isEqualToString:name])
            return index;
    }
    return -1;
}

static NSString *LanguageOf(CFTypeRef item)
{
    for (id qualifier in TagQualifiers(item)) {
        CFTypeRef qualifierRef = (__bridge CFTypeRef)qualifier;
        if ([TagURI(qualifierRef) isEqualToString:RevenantMetadataNamespaceXML] && [TagName(qualifierRef) isEqualToString:@"lang"])
            return TagString(qualifierRef);
    }
    return nil;
}

static CFIndex IndexOfLanguage(NSArray *items, NSString *language)
{
    CFIndex count = ListCount(items);
    for (CFIndex index = 0; index < count; index++) {
        if ([language isEqualToString:LanguageOf(ItemAt(items, index))])
            return index;
    }
    return -1;
}

static NSArray *LanguageQualifiers(NSString *language)
{
    CFTypeRef qualifier = RevenantMetadataTagNew(RevenantMetadataNamespaceXML, @"xml", @"lang", kCGImageMetadataTypeString, language, nil, nil);
    NSArray *qualifiers = @[(__bridge id)qualifier];
    CFRelease(qualifier);
    return qualifiers;
}

static BOOL IsDecimal(NSString *text)
{
    if (text.length == 0)
        return NO;
    for (NSUInteger index = 0; index < text.length; index++) {
        unichar character = [text characterAtIndex:index];
        if (character < '0' || character > '9')
            return NO;
    }
    return YES;
}

static BOOL IsSeparator(unichar character)
{
    return character == '.' || character == '[' || character == '?';
}

static RevenantMetadataStep *NameStep(NSString *token, RevenantMetadataStepKind kind)
{
    RevenantMetadataStep *step = [[RevenantMetadataStep alloc] init];
    step.kind = kind;
    NSRange colon = [token rangeOfString:@":"];
    if (colon.location == NSNotFound) {
        step.name = token;
    } else {
        step.prefix = [token substringToIndex:colon.location];
        step.name = [token substringFromIndex:colon.location + 1];
        if (step.prefix.length == 0)
            return nil;
    }
    if (step.name.length == 0)
        return nil;
    return step;
}

static NSArray *ParsePath(NSString *path)
{
    NSMutableArray *steps = [NSMutableArray array];
    NSUInteger length = path.length;
    NSUInteger index = 0;
    for (;;) {
        NSUInteger start = index;
        while (index < length && !IsSeparator([path characterAtIndex:index]))
            index++;
        if (index == start)
            return nil;
        RevenantMetadataStep *step = NameStep([path substringWithRange:NSMakeRange(start, index - start)], RevenantMetadataStepName);
        if (!step)
            return nil;
        [steps addObject:step];
        while (index < length && [path characterAtIndex:index] == '[') {
            NSUInteger close = index + 1;
            while (close < length && [path characterAtIndex:close] != ']')
                close++;
            if (close == length || close == index + 1)
                return nil;
            NSString *content = [path substringWithRange:NSMakeRange(index + 1, close - index - 1)];
            RevenantMetadataStep *selector = [[RevenantMetadataStep alloc] init];
            if (IsDecimal(content)) {
                selector.kind = RevenantMetadataStepIndex;
                selector.index = (NSUInteger)content.integerValue;
            } else {
                selector.kind = RevenantMetadataStepLanguage;
                selector.name = content;
            }
            [steps addObject:selector];
            index = close + 1;
        }
        if (index < length && [path characterAtIndex:index] == '?') {
            index++;
            start = index;
            while (index < length && !IsSeparator([path characterAtIndex:index]))
                index++;
            if (index == start)
                return nil;
            RevenantMetadataStep *qualifier = NameStep([path substringWithRange:NSMakeRange(start, index - start)], RevenantMetadataStepQualifier);
            if (!qualifier)
                return nil;
            [steps addObject:qualifier];
        }
        if (index == length)
            break;
        if ([path characterAtIndex:index] != '.')
            return nil;
        index++;
    }
    return steps;
}

static NSString *ResolveURI(RevenantMetadataStep *step, NSString *context, RevenantMetadataRegistry *registry)
{
    if ([step.prefix isEqualToString:@"xml"])
        return RevenantMetadataNamespaceXML;
    if (step.prefix)
        return [registry namespaceForPrefix:step.prefix];
    return context;
}

static CFTypeRef FindIn(NSArray *children, NSString *context, NSArray *steps, NSUInteger position, RevenantMetadataRegistry *registry)
{
    RevenantMetadataStep *step = steps[position];
    CFTypeRef node = NULL;
    switch (step.kind) {
        case RevenantMetadataStepName: {
            NSString *uri = ResolveURI(step, context, registry);
            CFIndex index = uri ? IndexOfName(children, uri, step.name) : -1;
            node = index >= 0 ? ItemAt(children, index) : NULL;
            break;
        }
        case RevenantMetadataStepIndex:
            node = step.index < ListCount(children) ? ItemAt(children, (CFIndex)step.index) : NULL;
            break;
        case RevenantMetadataStepLanguage: {
            CFIndex index = IndexOfLanguage(children, step.name);
            node = index >= 0 ? ItemAt(children, index) : NULL;
            break;
        }
        case RevenantMetadataStepQualifier:
            return NULL;
    }
    if (!node)
        return NULL;
    if (position + 1 == steps.count)
        return node;
    RevenantMetadataStep *next = steps[position + 1];
    if (next.kind == RevenantMetadataStepQualifier) {
        NSString *uri = ResolveURI(next, TagURI(node), registry);
        for (id qualifier in TagQualifiers(node)) {
            CFTypeRef qualifierRef = (__bridge CFTypeRef)qualifier;
            if ([TagURI(qualifierRef) isEqualToString:uri] && [TagName(qualifierRef) isEqualToString:next.name]) {
                return position + 2 == steps.count ? qualifierRef : NULL;
            }
        }
        return NULL;
    }
    return FindIn(TagChildren(node), TagURI(node), steps, position + 1, registry);
}

static CFTypeRef NewContainer(RevenantMetadataStep *next, NSString *uri, NSString *prefix, NSString *name)
{
    CGImageMetadataType type;
    switch (next.kind) {
        case RevenantMetadataStepIndex:
            type = kCGImageMetadataTypeArrayOrdered;
            break;
        case RevenantMetadataStepLanguage:
            type = kCGImageMetadataTypeAlternateText;
            break;
        case RevenantMetadataStepName:
            type = kCGImageMetadataTypeStructure;
            break;
        default:
            return NULL;
    }
    return RevenantMetadataTagNew(uri, prefix, name, type, nil, nil, nil);
}

static NSString *NumberText(CFNumberRef number)
{
    if (CFNumberIsFloatType(number)) {
        double value = 0;
        CFNumberGetValue(number, kCFNumberFloat64Type, &value);
        return [NSString stringWithFormat:@"%f", value];
    }
    long long value = 0;
    CFNumberGetValue(number, kCFNumberLongLongType, &value);
    return [NSString stringWithFormat:@"%lld", value];
}

static CFTypeRef NodeFromValue(CFTypeRef value, BOOL tagMode, NSString *uri, NSString *prefix, NSString *name, NSArray *qualifiers, CFTypeRef existing, RevenantMetadataRegistry *registry)
{
    CFTypeID valueType = CFGetTypeID(value);
    if (valueType == RevenantMetadataTagTypeID()) {
        if (!tagMode)
            return NULL;
        return (CFTypeRef)CFRetain(value);
    }
    CGImageMetadataType existingType = existing && IsContainerType(TagType(existing)) ? TagType(existing) : kCGImageMetadataTypeInvalid;
    if (valueType == CFStringGetTypeID()) {
        if (existingType == kCGImageMetadataTypeStructure)
            return RevenantMetadataTagNew(uri, prefix, name, existingType, (__bridge NSString *)value, nil, qualifiers);
        if (existingType != kCGImageMetadataTypeInvalid)
            return RevenantMetadataTagNew(uri, prefix, name, existingType, nil, nil, qualifiers);
        return RevenantMetadataTagNew(uri, prefix, name, kCGImageMetadataTypeString, (__bridge NSString *)value, nil, qualifiers);
    }
    if (valueType == CFNumberGetTypeID()) {
        if (existingType == kCGImageMetadataTypeStructure)
            return RevenantMetadataTagNew(uri, prefix, name, existingType, NumberText((CFNumberRef)value), nil, qualifiers);
        if (existingType != kCGImageMetadataTypeInvalid)
            return RevenantMetadataTagNew(uri, prefix, name, existingType, nil, nil, qualifiers);
        return RevenantMetadataTagNew(uri, prefix, name, kCGImageMetadataTypeString, NumberText((CFNumberRef)value), nil, qualifiers);
    }
    if (valueType == CFBooleanGetTypeID()) {
        if (existingType == kCGImageMetadataTypeStructure)
            return RevenantMetadataTagNew(uri, prefix, name, existingType, CFBooleanGetValue((CFBooleanRef)value) ? @"True" : @"False", nil, qualifiers);
        if (existingType != kCGImageMetadataTypeInvalid)
            return RevenantMetadataTagNew(uri, prefix, name, existingType, nil, nil, qualifiers);
        return RevenantMetadataTagNew(uri, prefix, name, kCGImageMetadataTypeString, CFBooleanGetValue((CFBooleanRef)value) ? @"True" : @"False", nil, qualifiers);
    }
    if (valueType == CFArrayGetTypeID()) {
        NSMutableArray *items = [NSMutableArray array];
        for (id element in (__bridge NSArray *)value) {
            CFTypeRef elementRef = (__bridge CFTypeRef)element;
            CFTypeID elementType = CFGetTypeID(elementRef);
            NSString *itemName = [NSString stringWithFormat:@"[%lu]", (unsigned long)items.count];
            if (elementType == RevenantMetadataTagTypeID()) {
                CFTypeRef item = RevenantMetadataTagNew(uri, prefix, itemName, TagType(elementRef), TagString(elementRef), TagChildren(elementRef), nil);
                [items addObject:(__bridge id)item];
                CFRelease(item);
            } else if (elementType == CFStringGetTypeID()) {
                CFTypeRef item = RevenantMetadataTagNew(uri, prefix, itemName, kCGImageMetadataTypeString, element, nil, nil);
                [items addObject:(__bridge id)item];
                CFRelease(item);
            } else if (elementType == CFNumberGetTypeID()) {
                CFTypeRef scalar = NodeFromValue(elementRef, NO, uri, prefix, itemName, nil, NULL, registry);
                if (scalar) {
                    [items addObject:(__bridge id)scalar];
                    CFRelease(scalar);
                }
            }
        }
        CGImageMetadataType type = existingType != kCGImageMetadataTypeInvalid ? existingType : kCGImageMetadataTypeArrayOrdered;
        if (existingType == kCGImageMetadataTypeAlternateText && items.count == 0)
            type = kCGImageMetadataTypeAlternateText;
        return RevenantMetadataTagNew(uri, prefix, name, type, nil, items, qualifiers);
    }
    if (valueType == CFDictionaryGetTypeID()) {
        NSMutableArray *fields = [NSMutableArray array];
        [(__bridge NSDictionary *)value enumerateKeysAndObjectsUsingBlock:^(id key, id object, BOOL *stop) {
            if (![key isKindOfClass:[NSString class]])
                return;
            CFTypeRef objectRef = (__bridge CFTypeRef)object;
            CFTypeID objectType = CFGetTypeID(objectRef);
            CFTypeRef field = NULL;
            if (objectType == RevenantMetadataTagTypeID()) {
                field = RevenantMetadataTagNew(uri, prefix, key, TagType(objectRef), TagString(objectRef), TagChildren(objectRef), nil);
            } else if (objectType == CFStringGetTypeID()) {
                field = RevenantMetadataTagNew(uri, prefix, key, kCGImageMetadataTypeString, object, nil, nil);
            }
            if (field) {
                [fields addObject:(__bridge id)field];
                CFRelease(field);
            }
        }];
        CGImageMetadataType type = existingType != kCGImageMetadataTypeInvalid ? existingType : kCGImageMetadataTypeStructure;
        return RevenantMetadataTagNew(uri, prefix, name, type, nil, fields, qualifiers);
    }
    return NULL;
}

static NSArray *SetIn(NSArray *children, NSString *context, NSArray *steps, NSUInteger position, CFTypeRef value, BOOL tagMode, RevenantMetadataRegistry *registry)
{
    RevenantMetadataStep *step = steps[position];
    BOOL last = position + 1 == steps.count;
    CFIndex count = ListCount(children);
    switch (step.kind) {
        case RevenantMetadataStepName: {
            NSString *uri = ResolveURI(step, context, registry);
            if (!uri)
                return nil;
            NSString *prefix = [registry prefixForNamespace:uri];
            CFIndex index = IndexOfName(children, uri, step.name);
            CFTypeRef existing = index >= 0 ? ItemAt(children, index) : NULL;
            if (last) {
                CFTypeRef node = NodeFromValue(value, tagMode, uri, prefix, step.name, nil, existing, registry);
                if (!node)
                    return ListCopy(children);
                NSArray *updated = ListWithItem(children, index, node);
                CFRelease(node);
                return updated;
            }
            CFTypeRef owned = existing ? CFRetain(existing) : NewContainer(steps[position + 1], uri, prefix, step.name);
            if (!owned)
                return nil;
            if (!IsContainerType(TagType(owned))) {
                CFRelease(owned);
                return nil;
            }
            NSArray *inner = SetIn(TagChildren(owned), uri, steps, position + 1, value, tagMode, registry);
            if (!inner) {
                CFRelease(owned);
                return nil;
            }
            CFTypeRef node = RevenantMetadataTagNew(uri, prefix, step.name, TagType(owned), nil, inner, TagQualifiers(owned));
            CFRelease(owned);
            NSArray *updated = ListWithItem(children, index, node);
            CFRelease(node);
            return updated;
        }
        case RevenantMetadataStepIndex: {
            if (step.index > (NSUInteger)count)
                return nil;
            CFIndex index = (CFIndex)step.index;
            CFTypeRef existing = index < count ? ItemAt(children, index) : NULL;
            NSString *itemName = [NSString stringWithFormat:@"[%ld]", (long)index];
            NSString *prefix = [registry prefixForNamespace:context];
            if (last) {
                CFTypeRef node = NodeFromValue(value, tagMode, context, prefix, itemName, existing ? TagQualifiers(existing) : nil, existing, registry);
                if (!node)
                    return ListCopy(children);
                NSArray *updated = ListWithItem(children, index < count ? index : -1, node);
                CFRelease(node);
                return updated;
            }
            CFTypeRef owned = existing ? CFRetain(existing) : NewContainer(steps[position + 1], context, prefix, itemName);
            if (!owned)
                return nil;
            if (!IsContainerType(TagType(owned))) {
                CFRelease(owned);
                return nil;
            }
            NSArray *inner = SetIn(TagChildren(owned), TagURI(owned), steps, position + 1, value, tagMode, registry);
            if (!inner) {
                CFRelease(owned);
                return nil;
            }
            CFTypeRef node = RevenantMetadataTagNew(context, prefix, itemName, TagType(owned), nil, inner, TagQualifiers(owned));
            CFRelease(owned);
            NSArray *updated = ListWithItem(children, index < count ? index : -1, node);
            CFRelease(node);
            return updated;
        }
        case RevenantMetadataStepLanguage: {
            CFIndex index = IndexOfLanguage(children, step.name);
            CFTypeRef existing = index >= 0 ? ItemAt(children, index) : NULL;
            NSString *itemName = [NSString stringWithFormat:@"[%@]", step.name];
            NSString *prefix = [registry prefixForNamespace:context];
            NSArray *qualifiers = LanguageQualifiers(step.name);
            if (last) {
                CFTypeRef node = NodeFromValue(value, tagMode, context, prefix, itemName, qualifiers, existing, registry);
                if (!node)
                    return ListCopy(children);
                NSArray *updated = ListWithItem(children, index, node);
                CFRelease(node);
                return updated;
            }
            CFTypeRef owned = existing ? CFRetain(existing) : NewContainer(steps[position + 1], context, prefix, itemName);
            if (!owned)
                return nil;
            if (!IsContainerType(TagType(owned))) {
                CFRelease(owned);
                return nil;
            }
            NSArray *inner = SetIn(TagChildren(owned), TagURI(owned), steps, position + 1, value, tagMode, registry);
            if (!inner) {
                CFRelease(owned);
                return nil;
            }
            CFTypeRef node = RevenantMetadataTagNew(context, prefix, itemName, TagType(owned), nil, inner, qualifiers);
            CFRelease(owned);
            NSArray *updated = ListWithItem(children, index, node);
            CFRelease(node);
            return updated;
        }
        case RevenantMetadataStepQualifier:
            return nil;
    }
    return nil;
}

static NSArray *RemoveIn(NSArray *children, NSString *context, NSArray *steps, NSUInteger position, RevenantMetadataRegistry *registry)
{
    RevenantMetadataStep *step = steps[position];
    BOOL last = position + 1 == steps.count;
    CFIndex index = -1;
    switch (step.kind) {
        case RevenantMetadataStepName: {
            NSString *uri = ResolveURI(step, context, registry);
            index = uri ? IndexOfName(children, uri, step.name) : -1;
            break;
        }
        case RevenantMetadataStepIndex:
            index = step.index < ListCount(children) ? (CFIndex)step.index : -1;
            break;
        case RevenantMetadataStepLanguage:
            index = IndexOfLanguage(children, step.name);
            break;
        case RevenantMetadataStepQualifier:
            return nil;
    }
    if (index < 0)
        return nil;
    if (last)
        return ListWithoutItem(children, index);
    CFTypeRef node = ItemAt(children, index);
    NSArray *inner = RemoveIn(TagChildren(node), TagURI(node), steps, position + 1, registry);
    if (!inner)
        return nil;
    CFTypeRef updated = RevenantMetadataTagNew(TagURI(node), TagPrefix(node), TagName(node), TagType(node), TagString(node), inner, TagQualifiers(node));
    NSArray *list = ListWithItem(children, index, updated);
    CFRelease(updated);
    return list;
}

static NSString *PathOfChild(NSString *parentPath, CFTypeRef child, CGImageMetadataType parentType, CFIndex index)
{
    if (parentType == kCGImageMetadataTypeAlternateText) {
        NSString *language = LanguageOf(child);
        if (language)
            return [parentPath stringByAppendingFormat:@"[%@]", language];
    }
    if (parentType == kCGImageMetadataTypeStructure)
        return [parentPath stringByAppendingFormat:@".%@", TagName(child)];
    return [parentPath stringByAppendingFormat:@"[%ld]", (long)index];
}

static BOOL EnumerateChildren(NSArray *children, NSString *parentPath, CGImageMetadataType parentType, BOOL recursive, CGImageMetadataTagBlock block)
{
    CFIndex count = ListCount(children);
    for (CFIndex index = 0; index < count; index++) {
        CFTypeRef child = ItemAt(children, index);
        NSString *path = parentPath ? PathOfChild(parentPath, child, parentType, index) : [NSString stringWithFormat:@"%@:%@", TagPrefix(child), TagName(child)];
        if (!block((__bridge CFStringRef)path, (CGImageMetadataTagRef)child))
            return NO;
        if (recursive && IsContainerType(TagType(child))) {
            if (!EnumerateChildren(TagChildren(child), path, TagType(child), recursive, block))
                return NO;
        }
    }
    return YES;
}

static CFTypeRef CopyTagAtPath(CGImageMetadataRef metadata, CGImageMetadataTagRef parent, CFStringRef path)
{
    NSArray *steps = ParsePath((__bridge NSString *)path);
    if (!steps)
        return NULL;
    RevenantMetadataRegistry *registry = RevenantMetadataRegistryOf(metadata);
    CFTypeRef found;
    if (parent)
        found = FindIn(TagChildren(parent), TagURI(parent), steps, 0, registry);
    else
        found = FindIn(RevenantMetadataTagsOf(metadata), nil, steps, 0, registry);
    return found ? (CFTypeRef)CFRetain(found) : NULL;
}

CFTypeID BACKPORT_IMPL(CGImageMetadataGetTypeID)(void)
{
    return MetadataTypeID();
}

CGMutableImageMetadataRef BACKPORT_IMPL(CGImageMetadataCreateMutable)(void)
{
    return (CGMutableImageMetadataRef)RevenantMetadataNew(nil, [RevenantMetadataRegistry standardRegistry]);
}

CGMutableImageMetadataRef BACKPORT_IMPL(CGImageMetadataCreateMutableCopy)(CGImageMetadataRef metadata)
{
    return (CGMutableImageMetadataRef)RevenantMetadataNew(RevenantMetadataTagsOf(metadata), RevenantMetadataRegistryOf(metadata));
}

CFTypeID BACKPORT_IMPL(CGImageMetadataTagGetTypeID)(void)
{
    return RevenantMetadataTagTypeID();
}

CGImageMetadataTagRef BACKPORT_IMPL(CGImageMetadataTagCreate)(CFStringRef xmlns, CFStringRef prefix, CFStringRef name, CGImageMetadataType type, CFTypeRef value)
{
    NSString *uri = (__bridge NSString *)xmlns;
    RevenantMetadataRegistry *registry = [RevenantMetadataRegistry standardRegistry];
    NSString *tagPrefix = [registry prefixForNamespace:uri] ?: (__bridge NSString *)prefix;
    if (!uri || !tagPrefix || !name || CFStringGetLength(name) == 0 || !value)
        return NULL;
    CFTypeRef node = NodeFromValue(value, NO, uri, tagPrefix, (__bridge NSString *)name, nil, NULL, registry);
    if (!node)
        return NULL;
    if (type != kCGImageMetadataTypeDefault && type != TagType(node)) {
        BOOL stringFromScalar = type == kCGImageMetadataTypeString && TagType(node) == kCGImageMetadataTypeString;
        if (!stringFromScalar) {
            CFRelease(node);
            return NULL;
        }
    }
    return (CGImageMetadataTagRef)node;
}

CFStringRef BACKPORT_IMPL(CGImageMetadataTagCopyNamespace)(CGImageMetadataTagRef tag)
{
    return (CFStringRef)CFRetain(RevenantMetadataTagStateOf(tag)->namespaceURI);
}

CFStringRef BACKPORT_IMPL(CGImageMetadataTagCopyPrefix)(CGImageMetadataTagRef tag)
{
    return (CFStringRef)CFRetain(RevenantMetadataTagStateOf(tag)->prefix);
}

CFStringRef BACKPORT_IMPL(CGImageMetadataTagCopyName)(CGImageMetadataTagRef tag)
{
    return (CFStringRef)CFRetain(RevenantMetadataTagStateOf(tag)->name);
}

CFTypeRef BACKPORT_IMPL(CGImageMetadataTagCopyValue)(CGImageMetadataTagRef tag)
{
    CGImageMetadataType type = TagType(tag);
    NSString *scalar = TagString(tag);
    if (scalar)
        return (CFTypeRef)CFBridgingRetain([scalar copy]);
    if (IsContainerType(type) && ListCount(TagChildren(tag)) == 0)
        return NULL;
    if (type == kCGImageMetadataTypeStructure) {
        NSMutableDictionary *fields = [NSMutableDictionary dictionary];
        for (id child in TagChildren(tag)) {
            CFTypeRef childRef = (__bridge CFTypeRef)child;
            fields[TagName(childRef)] = child;
        }
        return (CFTypeRef)CFBridgingRetain(fields);
    }
    if (IsContainerType(type)) {
        NSMutableArray *items = [NSMutableArray array];
        for (id child in TagChildren(tag))
            [items addObject:child];
        return (CFTypeRef)CFBridgingRetain(items);
    }
    return NULL;
}

CGImageMetadataType BACKPORT_IMPL(CGImageMetadataTagGetType)(CGImageMetadataTagRef tag)
{
    return TagType(tag);
}

CFArrayRef BACKPORT_IMPL(CGImageMetadataTagCopyQualifiers)(CGImageMetadataTagRef tag)
{
    NSArray *qualifiers = TagQualifiers(tag);
    if (ListCount(qualifiers) == 0)
        return NULL;
    NSMutableArray *copies = [NSMutableArray array];
    for (id qualifier in qualifiers)
        [copies addObject:qualifier];
    return (CFArrayRef)CFBridgingRetain(copies);
}

CFArrayRef BACKPORT_IMPL(CGImageMetadataCopyTags)(CGImageMetadataRef metadata)
{
    NSMutableArray *copies = [NSMutableArray array];
    for (id tag in RevenantMetadataTagsOf(metadata))
        [copies addObject:tag];
    return (CFArrayRef)CFBridgingRetain(copies);
}

CGImageMetadataTagRef BACKPORT_IMPL(CGImageMetadataCopyTagWithPath)(CGImageMetadataRef metadata, CGImageMetadataTagRef parent, CFStringRef path)
{
    return (CGImageMetadataTagRef)CopyTagAtPath(metadata, parent, path);
}

CFStringRef BACKPORT_IMPL(CGImageMetadataCopyStringValueWithPath)(CGImageMetadataRef metadata, CGImageMetadataTagRef parent, CFStringRef path)
{
    NSArray *steps = ParsePath((__bridge NSString *)path);
    if (!steps)
        return NULL;
    RevenantMetadataRegistry *registry = RevenantMetadataRegistryOf(metadata);
    CFTypeRef found = parent ? FindIn(TagChildren(parent), TagURI(parent), steps, 0, registry)
                             : FindIn(RevenantMetadataTagsOf(metadata), nil, steps, 0, registry);
    if (!found)
        return NULL;
    if (TagType(found) == kCGImageMetadataTypeAlternateText) {
        if (ListCount(TagChildren(found)) == 0)
            return NULL;
        found = ItemAt(TagChildren(found), 0);
    }
    if (IsContainerType(TagType(found)))
        return NULL;
    NSString *string = TagString(found);
    return string ? (CFStringRef)CFBridgingRetain([string copy]) : NULL;
}

bool BACKPORT_IMPL(CGImageMetadataRegisterNamespaceForPrefix)(CGMutableImageMetadataRef metadata, CFStringRef xmlns, CFStringRef prefix, CFErrorRef *err)
{
    NSString *uri = (__bridge NSString *)xmlns;
    NSString *name = (__bridge NSString *)prefix;
    RevenantMetadataRegistry *registry = RevenantMetadataRegistryOf(metadata);
    NSString *existing = [registry prefixForNamespace:uri];
    NSString *failure = nil;
    NSInteger code = 0;
    if (!uri.length || !name.length) {
        code = 2;
        failure = @"Error: The namespace and the prefix must not be empty.";
    } else if (existing && ![existing isEqualToString:name]) {
        code = 4;
        failure = [NSString stringWithFormat:@"Error: Cannot register the prefix '%@', '%@' is already associated with the prefix '%@'.", name, uri, existing];
    }
    if (failure) {
        if (err) {
            NSError *error = [NSError errorWithDomain:(__bridge NSString *)BACKPORT_IMPL(kCFErrorDomainCGImageMetadata) code:code userInfo:@{NSLocalizedDescriptionKey: failure}];
            *err = (CFErrorRef)CFBridgingRetain(error);
        }
        return false;
    }
    RevenantMetadataRegistry *updated = [registry registryByRegistering:uri prefix:name];
    CFTypeRef state = (CFTypeRef)metadata;
    ReleaseRef(&RevenantMetadataStateOf(state)->registry);
    RevenantMetadataStateOf(state)->registry = RetainedRef(updated);
    return true;
}

bool BACKPORT_IMPL(CGImageMetadataSetTagWithPath)(CGMutableImageMetadataRef metadata, CGImageMetadataTagRef parent, CFStringRef path, CGImageMetadataTagRef tag)
{
    NSArray *steps = ParsePath((__bridge NSString *)path);
    if (!steps || !tag)
        return false;
    RevenantMetadataRegistry *registry = RevenantMetadataRegistryOf(metadata);
    if (parent) {
        NSArray *updated = SetIn(TagChildren(parent), TagURI(parent), steps, 0, tag, YES, registry);
        if (!updated)
            return false;
        struct RevenantMetadataTagState *state = RevenantMetadataTagStateOf(parent);
        ReleaseRef(&state->children);
        state->children = RetainedRef(updated);
        return true;
    }
    NSArray *updated = SetIn(RevenantMetadataTagsOf(metadata), nil, steps, 0, tag, YES, registry);
    if (!updated)
        return false;
    ReleaseRef(&RevenantMetadataStateOf(metadata)->tags);
    RevenantMetadataStateOf(metadata)->tags = RetainedRef(updated);
    return true;
}

bool BACKPORT_IMPL(CGImageMetadataSetValueWithPath)(CGMutableImageMetadataRef metadata, CGImageMetadataTagRef parent, CFStringRef path, CFTypeRef value)
{
    NSArray *steps = ParsePath((__bridge NSString *)path);
    if (!steps || !value)
        return false;
    RevenantMetadataRegistry *registry = RevenantMetadataRegistryOf(metadata);
    if (parent) {
        NSArray *updated = SetIn(TagChildren(parent), TagURI(parent), steps, 0, value, NO, registry);
        if (!updated)
            return false;
        struct RevenantMetadataTagState *state = RevenantMetadataTagStateOf(parent);
        ReleaseRef(&state->children);
        state->children = RetainedRef(updated);
        return true;
    }
    NSArray *updated = SetIn(RevenantMetadataTagsOf(metadata), nil, steps, 0, value, NO, registry);
    if (!updated)
        return false;
    ReleaseRef(&RevenantMetadataStateOf(metadata)->tags);
    RevenantMetadataStateOf(metadata)->tags = RetainedRef(updated);
    return true;
}

bool BACKPORT_IMPL(CGImageMetadataRemoveTagWithPath)(CGMutableImageMetadataRef metadata, CGImageMetadataTagRef parent, CFStringRef path)
{
    NSArray *steps = ParsePath((__bridge NSString *)path);
    if (!steps)
        return false;
    RevenantMetadataRegistry *registry = RevenantMetadataRegistryOf(metadata);
    if (parent) {
        NSArray *updated = RemoveIn(TagChildren(parent), TagURI(parent), steps, 0, registry);
        if (!updated)
            return false;
        struct RevenantMetadataTagState *state = RevenantMetadataTagStateOf(parent);
        ReleaseRef(&state->children);
        state->children = RetainedRef(updated);
        return true;
    }
    NSArray *updated = RemoveIn(RevenantMetadataTagsOf(metadata), nil, steps, 0, registry);
    if (!updated)
        return false;
    ReleaseRef(&RevenantMetadataStateOf(metadata)->tags);
    RevenantMetadataStateOf(metadata)->tags = RetainedRef(updated);
    return true;
}

void BACKPORT_IMPL(CGImageMetadataEnumerateTagsUsingBlock)(CGImageMetadataRef metadata, CFStringRef rootPath, CFDictionaryRef options, CGImageMetadataTagBlock block)
{
    CFBooleanRef recursive = options ? CFDictionaryGetValue(options, BACKPORT_IMPL(kCGImageMetadataEnumerateRecursively)) : NULL;
    BOOL recurse = recursive && CFBooleanGetValue(recursive);
    if (!rootPath) {
        EnumerateChildren(RevenantMetadataTagsOf(metadata), nil, kCGImageMetadataTypeInvalid, recurse, block);
        return;
    }
    NSArray *steps = ParsePath((__bridge NSString *)rootPath);
    if (!steps)
        return;
    CFTypeRef found = FindIn(RevenantMetadataTagsOf(metadata), nil, steps, 0, RevenantMetadataRegistryOf(metadata));
    if (!found || !IsContainerType(TagType(found)))
        return;
    EnumerateChildren(TagChildren(found), (__bridge NSString *)rootPath, TagType(found), recurse, block);
}

static BOOL BridgeLookup(CFStringRef dictionaryName, CFStringRef propertyName, NSString **prefix, NSString **name)
{
    const char *dictionary = [(__bridge NSString *)dictionaryName UTF8String];
    const char *property = [(__bridge NSString *)propertyName UTF8String];
    if (!dictionary || !property)
        return NO;
    for (size_t index = 0; index < sizeof RevenantMetadataBridge / sizeof RevenantMetadataBridge[0]; index++) {
        const struct RevenantMetadataBridgeEntry *entry = &RevenantMetadataBridge[index];
        if (strcmp(entry->dictionary, dictionary) == 0 && strcmp(entry->key, property) == 0) {
            *prefix = @(entry->prefix);
            *name = @(entry->name);
            return YES;
        }
    }
    return NO;
}

bool BACKPORT_IMPL(CGImageMetadataSetValueMatchingImageProperty)(CGMutableImageMetadataRef metadata, CFStringRef dictionaryName, CFStringRef propertyName, CFTypeRef value)
{
    NSString *prefix = nil;
    NSString *name = nil;
    if (!BridgeLookup(dictionaryName, propertyName, &prefix, &name) || !value)
        return false;
    NSString *path = [NSString stringWithFormat:@"%@:%@", prefix, name];
    return CGImageMetadataSetValueWithPath(metadata, NULL, (__bridge CFStringRef)path, value);
}

CGImageMetadataTagRef BACKPORT_IMPL(CGImageMetadataCopyTagMatchingImageProperty)(CGImageMetadataRef metadata, CFStringRef dictionaryName, CFStringRef propertyName)
{
    NSString *prefix = nil;
    NSString *name = nil;
    if (!BridgeLookup(dictionaryName, propertyName, &prefix, &name))
        return NULL;
    NSString *path = [NSString stringWithFormat:@"%@:%@", prefix, name];
    return (CGImageMetadataTagRef)CopyTagAtPath(metadata, NULL, (__bridge CFStringRef)path);
}

NSDictionary *RevenantMetadataImageProperties(CFTypeRef metadata)
{
    NSMutableDictionary *groups = [NSMutableDictionary dictionary];
    NSMutableSet *claimed = [NSMutableSet set];
    for (size_t index = 0; index < sizeof RevenantMetadataBridge / sizeof RevenantMetadataBridge[0]; index++) {
        const struct RevenantMetadataBridgeEntry *entry = &RevenantMetadataBridge[index];
        NSString *path = [NSString stringWithFormat:@"%s:%s", entry->prefix, entry->name];
        if ([claimed containsObject:path])
            continue;
        CFTypeRef tag = CopyTagAtPath((CGImageMetadataRef)metadata, NULL, (__bridge CFStringRef)path);
        if (!tag)
            continue;
        [claimed addObject:path];
        NSString *value = TagString(tag);
        if (TagType(tag) == kCGImageMetadataTypeString && value) {
            NSString *group = [NSString stringWithUTF8String:entry->dictionary];
            NSMutableDictionary *properties = groups[group] ?: [NSMutableDictionary dictionary];
            properties[[NSString stringWithUTF8String:entry->key]] = value;
            groups[group] = properties;
        }
        CFRelease(tag);
    }
    return groups;
}
