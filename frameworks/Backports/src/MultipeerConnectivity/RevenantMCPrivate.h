#ifndef RevenantMCPrivate_h
#define RevenantMCPrivate_h

#import "RevenantMCNames.h"
#import <Foundation/Foundation.h>
#import <MultipeerConnectivity/MCPeerID.h>
#import <MultipeerConnectivity/MCSession.h>
#import <MultipeerConnectivity/MCError.h>
#import <MultipeerConnectivity/MCNearbyServiceAdvertiser.h>
#import <Security/Security.h>
#import <stdint.h>

#define REVENANT_MC_PROTOCOL_VERSION 1
#define REVENANT_MC_MAX_FRAME_PAYLOAD (16u * 1024u * 1024u)
#define REVENANT_MC_DATA_CHUNK 65536
#define REVENANT_MC_TXT_ENTRY_LIMIT 254
#define REVENANT_MC_SERVICE_TYPE_LIMIT 15
#define REVENANT_MC_TXT_KEY_DISPLAY_NAME @"_d"
#define REVENANT_MC_TXT_KEY_IDENTIFIER @"_rvid"
#define REVENANT_MC_TXT_KEY_VERSION @"_rvv"

typedef NS_ENUM(uint8_t, RevenantMCFrameType) {
    RevenantMCFrameHello = 1,
    RevenantMCFrameInvite = 2,
    RevenantMCFrameAccept = 3,
    RevenantMCFrameDecline = 4,
    RevenantMCFrameReliableData = 5,
    RevenantMCFrameUnreliableData = 6,
    RevenantMCFrameStreamOpen = 7,
    RevenantMCFrameStreamData = 8,
    RevenantMCFrameStreamClose = 9,
    RevenantMCFrameResourceBegin = 10,
    RevenantMCFrameResourceData = 11,
    RevenantMCFrameResourceEnd = 12,
    RevenantMCFrameGoodbye = 13,
    RevenantMCFrameIntroduce = 14,
    RevenantMCFrameResourceAck = 15,
};

typedef NS_ENUM(NSInteger, RevenantMCSecurity) {
    RevenantMCSecurityPlain,
    RevenantMCSecuritySecure,
    RevenantMCSecurityRefuse,
};

extern NSString *const RevenantMCSessionStateChanged;

BOOL RevenantMCValidServiceType(NSString *serviceType);
BOOL RevenantMCValidDiscoveryInfo(NSDictionary *info);
NSData *RevenantMCEncodePropertyList(id object);
id RevenantMCDecodePropertyList(NSData *data);
NSString *RevenantMCRandomInstanceName(void);
RevenantMCSecurity RevenantMCDecideSecurity(MCEncryptionPreference local, MCEncryptionPreference remote);
SecIdentityRef RevenantMCIdentityOf(NSArray *identity);
NSArray *RevenantMCAddresses(NSString *host, uint16_t port);
NSString *RevenantMCRemoteHost(int descriptor);
int RevenantMCConnectAny(NSArray *addresses, NSDate *deadline);

@interface MCPeerID (RevenantIdentity)
- (instancetype)initWithRevenantDisplayName:(NSString *)displayName identifier:(NSString *)identifier;
- (NSString *)revenantIdentifier;
@end

typedef void (^RevenantMCFrameHandler)(uint8_t type, NSData *payload);
typedef void (^RevenantMCCloseHandler)(void);

@class RevenantMCConnection;

@interface RevenantMCConnection : NSObject
- (instancetype)initWithSocket:(int)descriptor;
- (BOOL)readFrameType:(uint8_t *)type payload:(NSData **)payload;
- (BOOL)writeFrameType:(uint8_t)type payload:(NSData *)payload;
- (void)queueFrameType:(uint8_t)type payload:(NSData *)payload;
- (void)setDeadline:(NSDate *)deadline;
- (void)clearDeadline;
- (BOOL)secureAsServer:(BOOL)server identity:(SecIdentityRef)identity;
- (BOOL)completeHandshake;
- (NSArray *)peerCertificates;
- (BOOL)isSecure;
- (NSString *)remoteHost;
- (void)startReadingWithFrames:(RevenantMCFrameHandler)frames closed:(RevenantMCCloseHandler)closed;
- (void)closeAfterDraining:(NSTimeInterval)seconds;
- (void)close;
@end

@interface RevenantMCListener : NSObject
- (instancetype)initWithHandler:(void (^)(int descriptor))handler;
- (BOOL)start;
- (uint16_t)port;
- (void)stop;
@end

@interface MCSession (RevenantInternal)
- (dispatch_queue_t)revenantQueue;
- (uint16_t)revenantMeshPort;
- (void)revenantAttachConnection:(RevenantMCConnection *)connection peer:(MCPeerID *)peer secure:(BOOL)secure host:(NSString *)host port:(uint16_t)port initiated:(BOOL)initiated;
- (void)revenantInvitationFailedForPeer:(MCPeerID *)peer;
- (void)revenantDidChangePeer:(MCPeerID *)peer state:(MCSessionState)state;
@end

@interface MCNearbyServiceAdvertiser (RevenantInternal)
- (uint16_t)revenantListeningPort;
@end

void RevenantMCSendInvitation(NSArray *addresses, MCPeerID *peerID, MCSession *session, NSData *context, NSTimeInterval timeout, MCPeerID *myPeerID, BOOL mesh);

#endif
