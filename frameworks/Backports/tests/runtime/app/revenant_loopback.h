#import <Foundation/Foundation.h>

@interface RevenantLoopbackRequest : NSObject
@property (nonatomic, copy) NSString *method;
@property (nonatomic, copy) NSString *path;
@property (nonatomic, copy) NSDictionary *headers;
@property (nonatomic, copy) NSData *body;
@end

@interface RevenantLoopbackResponse : NSObject
@property (nonatomic, assign) NSInteger status;
@property (nonatomic, copy) NSData *body;
@property (nonatomic, copy) NSString *filePath;
@property (nonatomic, assign) BOOL closesWithoutAnswer;
@property (nonatomic, assign) NSTimeInterval secondsPerChunk;
+ (instancetype)responseWithStatus:(NSInteger)status body:(NSData *)body;
+ (instancetype)responseThatClosesWithoutAnswer;
+ (instancetype)responseWithJSON:(id)json;
+ (instancetype)responseWithFile:(NSString *)filePath;
@end

typedef RevenantLoopbackResponse *(^RevenantLoopbackHandler)(RevenantLoopbackRequest *request);

@interface RevenantLoopbackServer : NSObject
- (instancetype)initWithHandler:(RevenantLoopbackHandler)handler;
- (BOOL)start;
- (void)stop;
@property (nonatomic, readonly) NSUInteger port;
@end

@interface RevenantLoopbackProtocol : NSURLProtocol
+ (void)routeAppleCloudKitToPort:(NSUInteger)port;
+ (void)unroute;
@end
