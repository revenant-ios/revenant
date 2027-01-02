#include "../setup.h"
#include "../revenant_exchange.h"
#import <AVFoundation/AVFoundation.h>
#import <objc/runtime.h>
#import "RevenantLegibleOutput.h"

static BOOL RevenantSystemSelectsAutomatically;

static const NSTimeInterval RevenantAutomaticPoll = 0.05;
static const NSTimeInterval RevenantAutomaticSettle = 0.3;
static const NSTimeInterval RevenantAutomaticLimit = 10;

@implementation RevenantAutomaticChoice {
    __weak AVPlayerItem *_item;
    AVMediaSelectionGroup *_group;
    AVPlayerItem *_fresh;
    AVPlayer *_player;
    BOOL _cancelled;
    NSTimeInterval _waited;
    NSTimeInterval _ready;
}

- (instancetype)initWithItem:(AVPlayerItem *)item group:(AVMediaSelectionGroup *)group
{
    if ((self = [super init])) {
        _item = item;
        _group = group;
    }
    return self;
}

- (AVMediaSelectionGroup *)group
{
    return _group;
}

- (void)cancel
{
    @synchronized (self) {
        _cancelled = YES;
    }
}

- (BOOL)isCancelled
{
    @synchronized (self) {
        return _cancelled;
    }
}

- (void)start
{
    AVPlayerItem *item = _item;
    if (!item || [self isCancelled])
        return;
    _fresh = [AVPlayerItem playerItemWithAsset:item.asset];
    _player = [AVPlayer playerWithPlayerItem:_fresh];
    [self wait];
}

- (void)wait
{
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(RevenantAutomaticPoll * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [self check]; });
}

- (void)check
{
    AVPlayerItem *item = _item;
    if (!item || [self isCancelled])
        return;
    _waited += RevenantAutomaticPoll;
    if (_fresh.status == AVPlayerItemStatusReadyToPlay) {
        AVMediaSelectionOption *option = [_fresh selectedMediaOptionInMediaSelectionGroup:_group];
        _ready += RevenantAutomaticPoll;
        if (!option && _ready < RevenantAutomaticSettle) {
            [self wait];
            return;
        }
        [item revenant_finishAutomaticChoice:self];
        [item revenant_selectMediaOption:option inMediaSelectionGroup:_group];
        [item revenant_selectionDidChange];
        return;
    }
    if (_fresh.status == AVPlayerItemStatusFailed || _waited >= RevenantAutomaticLimit) {
        [item revenant_finishAutomaticChoice:self];
        fprintf(stderr, "revenant: the automatic choice of %s cannot be read: %s\n", [[item.asset description] UTF8String],
                _fresh.error ? [[_fresh.error localizedDescription] UTF8String] : "the item did not become ready");
        return;
    }
    [self wait];
}

@end

void RevenantSelectAutomatically(AVPlayerItem *item, AVMediaSelectionGroup *group)
{
    if (!group)
        return;
    RevenantAutomaticChoice *choice = [[RevenantAutomaticChoice alloc] initWithItem:item group:group];
    [item revenant_replaceAutomaticChoiceInGroup:group with:choice];
    dispatch_async(dispatch_get_main_queue(), ^{ [choice start]; });
}

@implementation AVPlayerItem (RevenantAutomaticSelection7)

- (void)revenant_selectMediaOptionAutomaticallyInMediaSelectionGroup:(AVMediaSelectionGroup *)group
{
    if (!RevenantSystemSelectsAutomatically) {
        RevenantSelectAutomatically(self, group);
        return;
    }
    [self revenant_selectMediaOptionAutomaticallyInMediaSelectionGroup:group];
    [self revenant_selectionDidChange];
}

@end

REVENANT_SETUP(start, revenant_install_automatic_selection7)
{
    Class cls = [AVPlayerItem class];
    SEL original = @selector(selectMediaOptionAutomaticallyInMediaSelectionGroup:);
    SEL replacement = @selector(revenant_selectMediaOptionAutomaticallyInMediaSelectionGroup:);
    Method system = class_getInstanceMethod(cls, original);
    if (system) {
        RevenantSystemSelectsAutomatically = YES;
        revenant_exchange(cls, NO, original, replacement);
        return;
    }
    Method own = class_getInstanceMethod(cls, replacement);
    class_addMethod(cls, original, method_getImplementation(own), method_getTypeEncoding(own));
}
