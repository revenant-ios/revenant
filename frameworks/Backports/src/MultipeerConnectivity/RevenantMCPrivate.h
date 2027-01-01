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
};

BOOL RevenantMCValidServiceType(NSString *serviceType);
BOOL RevenantMCValidDiscoveryInfo(NSDictionary *info);
NSData *RevenantMCEncodePropertyList(id object);
id RevenantMCDecodePropertyList(NSData *data);
NSString *RevenantMCRandomInstanceName(void);

@interface MCPeerID (RevenantIdentity)
- (instancetype)initWithRevenantDisplayName:(NSString *)displayName identifier:(NSString *)identifier;
- (NSString *)revenantIdentifier;
@end

typedef NS_ENUM(NSInteger, RevenantMCSecurity) {
    RevenantMCSecurityPlain,
    RevenantMCSecuritySecure,
    RevenantMCSecurityRefuse,
};

RevenantMCSecurity RevenantMCDecideSecurity(MCEncryptionPreference local, MCEncryptionPreference remote, BOOL serverHasIdentity);
SecIdentityRef RevenantMCIdentityOf(NSArray *identity);

typedef void (^RevenantMCFrameHandler)(uint8_t type, NSData *payload);
typedef void (^RevenantMCCloseHandler)(void);

@class RevenantMCConnection;

extern NSString *const RevenantMCSessionStateChanged;

@interface MCSession (RevenantInternal)
- (dispatch_queue_t)revenantQueue;
- (void)revenantDidChangePeer:(MCPeerID *)peer state:(MCSessionState)state;
- (void)revenantAttachConnection:(RevenantMCConnection *)connection peer:(MCPeerID *)peer secure:(BOOL)secure;
- (void)revenantInvitationFailedForPeer:(MCPeerID *)peer;
@end

@interface MCNearbyServiceAdvertiser (RevenantInternal)
- (uint16_t)revenantListeningPort;
@end

void RevenantMCSendInvitation(NSData *address, MCPeerID *peerID, MCSession *session, NSData *context, NSTimeInterval timeout, MCPeerID *myPeerID);

@interface RevenantMCConnection : NSObject
- (instancetype)initWithSocket:(int)descriptor;
- (BOOL)readFrameType:(uint8_t *)type payload:(NSData **)payload;
- (BOOL)writeFrameType:(uint8_t)type payload:(NSData *)payload;
- (void)queueFrameType:(uint8_t)type payload:(NSData *)payload;
- (BOOL)secureAsServer:(BOOL)server identity:(SecIdentityRef)identity;
- (BOOL)completeHandshake;
- (NSArray *)peerCertificates;
- (BOOL)isSecure;
- (void)startReadingWithFrames:(RevenantMCFrameHandler)frames closed:(RevenantMCCloseHandler)closed;
- (void)close;
@end

#endif
