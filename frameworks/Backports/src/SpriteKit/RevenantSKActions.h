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

@interface SKAction (RevenantRuntime)
- (RevenantSKActionKind)revenantKind;
- (NSUInteger)revenantChannelCount;
- (RevenantSKChannelSpec)revenantChannelAtIndex:(NSUInteger)index;
- (NSArray<SKAction *> *)revenantChildren;
- (NSInteger)revenantRepeatCount;
- (BOOL)revenantIsInstant;
- (void)revenantPerformInstantOn:(SKNode *)node;
- (void)revenantCustomOn:(SKNode *)node elapsed:(CGFloat)elapsed;
- (float)revenantTimingValueAt:(float)fraction;
- (NSData *)revenantPathPoints;
- (NSData *)revenantPathCumulative;
- (BOOL)revenantAsOffset;
- (BOOL)revenantOrientToPath;
- (NSArray *)revenantTextures;
- (NSTimeInterval)revenantTimePerFrame;
- (BOOL)revenantRestoresTexture;
- (NSString *)revenantUnbuiltText;
@end

@interface RevenantSKActionRun : NSObject
- (instancetype)initWithAction:(SKAction *)action key:(NSString *)key completion:(void (^)(void))completion;
@property (nonatomic, readonly) SKAction *action;
@property (nonatomic, readonly) NSString *key;
@property (nonatomic, readonly) void (^completion)(void);
@property (nonatomic, readonly) BOOL started;
@property (nonatomic, readonly) BOOL finishedRun;
@property (nonatomic) BOOL removed;
@property (nonatomic) BOOL begun;
@property (nonatomic) BOOL ignorePause;
@property (nonatomic) NSInteger deadFrames;
- (BOOL)advanceOn:(SKNode *)node by:(NSTimeInterval)dt leftover:(NSTimeInterval *)leftover;
@end

#ifdef __cplusplus
extern "C" {
#endif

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
