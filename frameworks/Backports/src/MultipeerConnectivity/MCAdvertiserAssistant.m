#import "RevenantMCPrivate.h"
#import <UIKit/UIKit.h>
#import <MultipeerConnectivity/MCAdvertiserAssistant.h>

@interface MCAdvertiserAssistant () <MCNearbyServiceAdvertiserDelegate, UIAlertViewDelegate>
@end

@implementation MCAdvertiserAssistant {
    MCNearbyServiceAdvertiser *_advertiser;
    MCSession *_session;
    NSString *_serviceType;
    NSDictionary *_discoveryInfo;
    __weak id<MCAdvertiserAssistantDelegate> _delegate;
    UIAlertView *_alert;
    void (^_answer)(BOOL, MCSession *);
}

- (instancetype)initWithServiceType:(NSString *)serviceType discoveryInfo:(NSDictionary *)info session:(MCSession *)session
{
    if ((self = [super init])) {
        _session = session;
        _serviceType = [serviceType copy];
        _discoveryInfo = [info copy];
        _advertiser = [[MCNearbyServiceAdvertiser alloc] initWithPeer:session.myPeerID discoveryInfo:info serviceType:serviceType];
        _advertiser.delegate = self;
    }
    return self;
}

- (void)dealloc
{
    _alert.delegate = nil;
    [_alert dismissWithClickedButtonIndex:_alert.cancelButtonIndex animated:NO];
    if (_answer) {
        _answer(NO, nil);
    }
}

- (MCSession *)session
{
    return _session;
}

- (NSDictionary *)discoveryInfo
{
    return _discoveryInfo;
}

- (NSString *)serviceType
{
    return _serviceType;
}

- (id<MCAdvertiserAssistantDelegate>)delegate
{
    return _delegate;
}

- (void)setDelegate:(id<MCAdvertiserAssistantDelegate>)delegate
{
    _delegate = delegate;
}

- (void)start
{
    [_advertiser startAdvertisingPeer];
}

- (void)stop
{
    [_advertiser stopAdvertisingPeer];
}

- (void)advertiser:(MCNearbyServiceAdvertiser *)advertiser didReceiveInvitationFromPeer:(MCPeerID *)peerID withContext:(NSData *)context invitationHandler:(void (^)(BOOL, MCSession *))invitationHandler
{
    if (_alert != nil) {
        invitationHandler(NO, nil);
        return;
    }
    _answer = [invitationHandler copy];
    _alert = [[UIAlertView alloc] initWithTitle:@"Invitation" message:[NSString stringWithFormat:@"%@ wants to join.", peerID.displayName] delegate:self cancelButtonTitle:@"Decline" otherButtonTitles:@"Accept", nil];
    if ([self.delegate respondsToSelector:@selector(advertiserAssistantWillPresentInvitation:)]) {
        [self.delegate advertiserAssistantWillPresentInvitation:self];
    }
    [_alert show];
}

- (void)alertView:(UIAlertView *)alertView clickedButtonAtIndex:(NSInteger)buttonIndex
{
    BOOL accepted = buttonIndex != alertView.cancelButtonIndex;
    void (^answer)(BOOL, MCSession *) = _answer;
    _answer = nil;
    _alert = nil;
    answer(accepted, accepted ? _session : nil);
    if ([self.delegate respondsToSelector:@selector(advertiserAssistantDidDismissInvitation:)]) {
        [self.delegate advertiserAssistantDidDismissInvitation:self];
    }
}

@end
