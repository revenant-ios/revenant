#if defined(REVENANT_HOST_BUILD)
#define MCPeerID RevenantMCPeerID
#endif

#import <Foundation/Foundation.h>
#import <MultipeerConnectivity/MultipeerConnectivity.h>

static void report_raise(NSString *label, void (^body)(void))
{
    @try {
        body();
        printf("%s: no exception\n", label.UTF8String);
    } @catch (NSException *exception) {
        printf("%s: raised %s\n", label.UTF8String, exception.name.UTF8String);
    }
}

static NSString *class_name(Class cls)
{
    NSString *name = NSStringFromClass(cls);
#if defined(REVENANT_HOST_BUILD)
    if ([name hasPrefix:@"Revenant"]) {
        name = [name substringFromIndex:strlen("Revenant")];
    }
#endif
    return name;
}

static void print_peer(NSString *label, MCPeerID *peer)
{
    printf("%s class: %s\n", label.UTF8String, class_name([peer class]).UTF8String);
    printf("%s displayName: %s\n", label.UTF8String, peer.displayName ? peer.displayName.UTF8String : "nil");
    printf("%s displayName bytes: %lu\n", label.UTF8String, (unsigned long)[peer.displayName lengthOfBytesUsingEncoding:NSUTF8StringEncoding]);
}

static void check_name(NSString *name)
{
    NSString *label = [NSString stringWithFormat:@"name %lu bytes", (unsigned long)[name lengthOfBytesUsingEncoding:NSUTF8StringEncoding]];
    report_raise(label, ^{
        MCPeerID *peer = [[MCPeerID alloc] initWithDisplayName:name];
        printf("%s accepted: %s\n", label.UTF8String, peer.displayName.UTF8String);
    });
}

int main(void)
{
    @autoreleasepool {
        MCPeerID *alice = [[MCPeerID alloc] initWithDisplayName:@"Alice"];
        print_peer(@"alice", alice);
        printf("supports secure coding: %d\n", [MCPeerID supportsSecureCoding]);
        printf("responds to copy: %d\n", [alice respondsToSelector:@selector(copyWithZone:)]);

        MCPeerID *aliceAgain = [[MCPeerID alloc] initWithDisplayName:@"Alice"];
        MCPeerID *bob = [[MCPeerID alloc] initWithDisplayName:@"Bob"];
        printf("same name isEqual: %d\n", [alice isEqual:aliceAgain]);
        printf("same name hash equal: %d\n", [alice hash] == [aliceAgain hash]);
        printf("different name isEqual: %d\n", [alice isEqual:bob]);
        printf("isEqual self: %d\n", [alice isEqual:alice]);
        printf("isEqual string: %d\n", [alice isEqual:@"Alice"]);
        printf("isEqual nil: %d\n", [alice isEqual:nil]);

        NSMutableString *source = [NSMutableString stringWithString:@"Carol"];
        MCPeerID *carol = [[MCPeerID alloc] initWithDisplayName:source];
        [source appendString:@" changed"];
        printf("name copied from source: %s\n", carol.displayName.UTF8String);

        check_name(@"");
        check_name(@"a");
        check_name([@"" stringByPaddingToLength:63 withString:@"x" startingAtIndex:0]);
        check_name([@"" stringByPaddingToLength:64 withString:@"x" startingAtIndex:0]);
        check_name(@"Caf\u00e9");
        check_name([@"" stringByPaddingToLength:31 withString:@"\u00e9" startingAtIndex:0]);
        check_name([@"" stringByPaddingToLength:32 withString:@"\u00e9" startingAtIndex:0]);
        check_name(@"line\nbreak");
        check_name(@"tab\there");
        check_name(@"  spaced  ");
        report_raise(@"nil name", ^{
            MCPeerID *peer = [[MCPeerID alloc] initWithDisplayName:nil];
            printf("nil name result: %s\n", peer ? "object" : "nil");
        });
        report_raise(@"plain init", ^{
            MCPeerID *peer = [[MCPeerID alloc] init];
            printf("plain init result: %s\n", peer ? "object" : "nil");
            printf("plain init displayName: %s\n", peer.displayName ? peer.displayName.UTF8String : "nil");
        });

        NSData *archived = [NSKeyedArchiver archivedDataWithRootObject:alice];
        MCPeerID *decoded = [NSKeyedUnarchiver unarchivedObjectOfClass:[MCPeerID class] fromData:archived error:NULL];
        printf("decoded class: %s\n", decoded ? class_name([decoded class]).UTF8String : "nil");
        if (decoded) {
            print_peer(@"decoded", decoded);
            printf("decoded isEqual original: %d\n", [decoded isEqual:alice]);
            printf("decoded hash equal original: %d\n", [decoded hash] == [alice hash]);
            printf("decoded isEqual bob: %d\n", [decoded isEqual:bob]);
        }
        MCPeerID *copied = [alice copy];
        printf("copy class: %s\n", copied ? class_name([copied class]).UTF8String : "nil");
        printf("copy is the same object: %d\n", copied == alice);
        printf("copy isEqual original: %d\n", [copied isEqual:alice]);
        if (copied) {
            print_peer(@"copy", copied);
        }
    }
    return 0;
}
