#ifndef RevenantSKActions_h
#define RevenantSKActions_h

#import <Foundation/Foundation.h>
#import <SpriteKit/SpriteKit.h>

typedef NS_ENUM(NSInteger, RevenantSKActionKind) {
    RevenantSKActionKindChannels,
    RevenantSKActionKindWait,
    RevenantSKActionKindCustom,
    RevenantSKActionKindBlock,
    RevenantSKActionKindHide,
    RevenantSKActionKindUnhide,
    RevenantSKActionKindRemove,
    RevenantSKActionKindSequence,
    RevenantSKActionKindGroup,
    RevenantSKActionKindRepeat,
    RevenantSKActionKindFollowPath,
    RevenantSKActionKindAnimate,
    RevenantSKActionKindTexture,
    RevenantSKActionKindUnbuilt,
    RevenantSKActionKindRunOnChild,
};

typedef NS_ENUM(NSInteger, RevenantSKChannel) {
    RevenantSKChannelPositionX,
    RevenantSKChannelPositionY,
    RevenantSKChannelRotation,
    RevenantSKChannelScaleX,
    RevenantSKChannelScaleY,
    RevenantSKChannelAlpha,
    RevenantSKChannelSpriteWidth,
    RevenantSKChannelSpriteHeight,
    RevenantSKChannelColorRed,
    RevenantSKChannelColorGreen,
    RevenantSKChannelColorBlue,
    RevenantSKChannelColorAlpha,
    RevenantSKChannelBlendFactor,
    RevenantSKChannelSpeed,
};

typedef NS_ENUM(NSInteger, RevenantSKChannelMode) {
    RevenantSKChannelModeAbsolute,
    RevenantSKChannelModeRelative,
    RevenantSKChannelModeMultiplicative,
    RevenantSKChannelModeAbsoluteShortestArc,
    RevenantSKChannelModeToSize,
};

typedef struct {
    RevenantSKChannel channel;
    RevenantSKChannelMode mode;
    CGFloat value;
} RevenantSKChannelSpec;

@interface SKAction (RevenantConstruction)
+ (instancetype)revenantLeafWithDuration:(NSTimeInterval)duration specs:(RevenantSKChannelSpec *)specs count:(NSUInteger)count;
+ (instancetype)revenantCompoundKind:(RevenantSKActionKind)kind children:(NSArray<SKAction *> *)children repeat:(NSInteger)repeat;
+ (instancetype)revenantUnbuiltNamed:(NSString *)name text:(NSString *)text;
@end

@interface RevenantSKActionRun : NSObject {
@package
    SKAction *_action;
    NSString *_key;
    void (^_completion)(void);
    BOOL _removed;
    BOOL _begun;
    BOOL _ignorePause;
}
- (instancetype)initWithAction:(SKAction *)action key:(NSString *)key completion:(void (^)(void))completion;
@end

#ifdef __cplusplus
extern "C" {
#endif

BOOL RevenantSKAdvanceRun(__unsafe_unretained RevenantSKActionRun *run, __unsafe_unretained SKNode *node, NSTimeInterval dt);
BOOL RevenantSKFindScene(__unsafe_unretained SKNode *node, __unsafe_unretained SKScene *scene, BOOL *paused, CGFloat *speed);
void RevenantSKRunAction(SKNode *node, SKAction *action, NSString *key, void (^completion)(void));
void RevenantSKRemoveActionForKey(SKNode *node, NSString *key);
void RevenantSKRemoveAllActions(SKNode *node);
SKAction *RevenantSKActionForKey(SKNode *node, NSString *key);
BOOL RevenantSKHasActions(SKNode *node);
void RevenantSKStepActions(SKScene *scene, NSTimeInterval now);

#ifdef __cplusplus
}
#endif

#endif
