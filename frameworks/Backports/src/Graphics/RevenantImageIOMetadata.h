#import <Foundation/Foundation.h>
#import <ImageIO/ImageIO.h>

struct RevenantMetadataTagState {
    CFTypeRef namespaceURI;
    CFTypeRef prefix;
    CFTypeRef name;
    CGImageMetadataType type;
    CFTypeRef string;
    CFTypeRef children;
    CFTypeRef qualifiers;
};

struct RevenantMetadataBridgeEntry {
    const char *dictionary;
    const char *key;
    const char *prefix;
    const char *name;
};

struct RevenantMetadataState {
    CFTypeRef tags;
    CFTypeRef registry;
};

@interface RevenantMetadataRegistry : NSObject
@property (nonatomic, readonly) NSDictionary<NSString *, NSString *> *prefixByNamespace;
@property (nonatomic, readonly) NSDictionary<NSString *, NSString *> *namespaceByPrefix;
+ (instancetype)standardRegistry;
- (instancetype)initWithPrefixByNamespace:(NSDictionary<NSString *, NSString *> *)prefixByNamespace;
- (NSString *)prefixForNamespace:(NSString *)uri;
- (NSString *)namespaceForPrefix:(NSString *)prefix;
- (RevenantMetadataRegistry *)registryByRegistering:(NSString *)uri prefix:(NSString *)prefix;
@end

extern NSString *const RevenantMetadataNamespaceXML;
extern NSString *const RevenantMetadataNamespaceImageIO;

struct RevenantMetadataTagState *RevenantMetadataTagStateOf(CFTypeRef tag);
struct RevenantMetadataState *RevenantMetadataStateOf(CFTypeRef metadata);
CFTypeID RevenantMetadataTagTypeID(void);
CFTypeRef RevenantMetadataTagNew(NSString *uri, NSString *prefix, NSString *name, CGImageMetadataType type, NSString *string, NSArray *children, NSArray *qualifiers);
CFTypeRef RevenantMetadataNew(NSArray *tags, RevenantMetadataRegistry *registry);
NSArray *RevenantMetadataTagsOf(CFTypeRef metadata);
RevenantMetadataRegistry *RevenantMetadataRegistryOf(CFTypeRef metadata);

NSData *RevenantMetadataSerializeXMP(NSArray *tags);
CFTypeRef RevenantMetadataParseXMP(NSData *data);

NSDictionary *RevenantMetadataImageProperties(CFTypeRef metadata);
