#if defined(REVENANT_HOST_BUILD)
#define SKAction RevenantSKAction
#endif

#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <SpriteKit/SpriteKit.h>
#import "RevenantSKActions.h"

static char RevenantSKNodeStateKey;
static BOOL revenant_stepping = NO;
static NSTimeInterval revenant_now = 0;

@interface RevenantSKNodeState : NSObject
@property (nonatomic, weak) SKNode *node;
@property (nonatomic, strong) NSMutableArray<RevenantSKActionRun *> *runs;
@property (nonatomic) NSTimeInterval lastTime;
@property (nonatomic) BOOL hasLastTime;
@property (nonatomic) BOOL registered;
@property (nonatomic) BOOL inRegistry;
@end

@implementation RevenantSKNodeState

@synthesize node = _node;
@synthesize runs = _runs;
@synthesize lastTime = _lastTime;
@synthesize hasLastTime = _hasLastTime;
@synthesize registered = _registered;
@synthesize inRegistry = _inRegistry;

@end

static NSMutableArray<RevenantSKNodeState *> *revenant_registry(void)
{
    static NSMutableArray<RevenantSKNodeState *> *registry = nil;
    if (!registry) {
        registry = [NSMutableArray array];
    }
    return registry;
}

static RevenantSKNodeState *revenant_state(SKNode *node, BOOL create)
{
    RevenantSKNodeState *state = objc_getAssociatedObject(node, &RevenantSKNodeStateKey);
    if (!state && create) {
        state = [[RevenantSKNodeState alloc] init];
        state.node = node;
        state.runs = [NSMutableArray array];
        objc_setAssociatedObject(node, &RevenantSKNodeStateKey, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return state;
}

static void revenant_register(RevenantSKNodeState *state)
{
    if (state.registered) {
        return;
    }
    state.registered = YES;
    state.hasLastTime = revenant_stepping;
    state.lastTime = revenant_now;
    if (!state.inRegistry) {
        state.inRegistry = YES;
        [revenant_registry() addObject:state];
    }
}

static void revenant_unregister(RevenantSKNodeState *state)
{
    state.registered = NO;
    state.hasLastTime = NO;
}

static RevenantSKActionRun *revenant_run_with_key(RevenantSKNodeState *state, NSString *key)
{
    if (!key) {
        return nil;
    }
    for (RevenantSKActionRun *run in state.runs) {
        if (!run.removed && [run.key isEqualToString:key]) {
            return run;
        }
    }
    return nil;
}

static void revenant_drop(RevenantSKNodeState *state, RevenantSKActionRun *run)
{
    run.removed = YES;
    if (!revenant_stepping) {
        [state.runs removeObject:run];
        if (state.runs.count == 0) {
            revenant_unregister(state);
        }
    }
}

static void revenant_compact(RevenantSKNodeState *state)
{
    NSMutableArray<RevenantSKActionRun *> *runs = state.runs;
    for (NSUInteger index = runs.count; index-- > 0;) {
        if (runs[index].removed) {
            [runs removeObjectAtIndex:index];
        }
    }
    if (runs.count == 0) {
        revenant_unregister(state);
    }
}

void RevenantSKRunAction(SKNode *node, SKAction *action, NSString *key, void (^completion)(void))
{
    RevenantSKNodeState *state = revenant_state(node, YES);
    RevenantSKActionRun *existing = revenant_run_with_key(state, key);
    if (existing) {
        revenant_drop(state, existing);
    }
    RevenantSKActionRun *run = [[RevenantSKActionRun alloc] initWithAction:action key:key completion:completion];
    [state.runs addObject:run];
    revenant_register(state);
}

void RevenantSKRemoveActionForKey(SKNode *node, NSString *key)
{
    RevenantSKNodeState *state = revenant_state(node, NO);
    RevenantSKActionRun *run = state ? revenant_run_with_key(state, key) : nil;
    if (run) {
        revenant_drop(state, run);
    }
}

void RevenantSKRemoveAllActions(SKNode *node)
{
    RevenantSKNodeState *state = revenant_state(node, NO);
    if (!state) {
        return;
    }
    for (RevenantSKActionRun *run in state.runs) {
        run.removed = YES;
    }
    if (!revenant_stepping) {
        [state.runs removeAllObjects];
    }
    revenant_unregister(state);
}

SKAction *RevenantSKActionForKey(SKNode *node, NSString *key)
{
    RevenantSKNodeState *state = revenant_state(node, NO);
    return state ? revenant_run_with_key(state, key).action : nil;
}

BOOL RevenantSKHasActions(SKNode *node)
{
    RevenantSKNodeState *state = revenant_state(node, NO);
    if (!state) {
        return NO;
    }
    for (RevenantSKActionRun *run in state.runs) {
        if (!run.removed) {
            return YES;
        }
    }
    return NO;
}

static SKNode *revenant_root(SKNode *node)
{
    SKNode *root = node;
    while (root.parent) {
        root = root.parent;
    }
    return root;
}

static BOOL revenant_frozen_by_ancestor(SKNode *node)
{
    for (SKNode *ancestor = node.parent; ancestor; ancestor = ancestor.parent) {
        if (ancestor.speed != 1) {
            return YES;
        }
    }
    return NO;
}

static BOOL revenant_paused_with_ancestors(SKNode *node)
{
    for (SKNode *current = node; current; current = current.parent) {
        if (current.paused) {
            return YES;
        }
    }
    return NO;
}

static void revenant_step_node(RevenantSKNodeState *state, SKNode *node, SKScene *scene, NSTimeInterval now)
{
    if (revenant_frozen_by_ancestor(node)) {
        return;
    }
    NSMutableArray<RevenantSKActionRun *> *runs = state.runs;
    BOOL paused = revenant_paused_with_ancestors(node);
    if (paused) {
        for (RevenantSKActionRun *run in runs) {
            if (!run.begun && !run.removed) {
                run.begun = YES;
                run.ignorePause = YES;
                run.deadFrames = 2;
            }
        }
    }
    BOOL anyRunning = NO;
    for (RevenantSKActionRun *run in runs) {
        if (!run.removed && (!paused || run.ignorePause)) {
            anyRunning = YES;
            break;
        }
    }
    if (!anyRunning) {
        return;
    }
    NSTimeInterval dt = 0;
    if (state.hasLastTime) {
        dt = now - state.lastTime;
    }
    state.lastTime = now;
    state.hasLastTime = YES;
    NSTimeInterval nodeDt = dt * node.speed;
    NSUInteger started = runs.count;
    for (NSUInteger index = 0; index < started && index < runs.count; index++) {
        RevenantSKActionRun *run = runs[index];
        if (run.removed || (paused && !run.ignorePause)) {
            continue;
        }
        run.begun = YES;
        if (run.deadFrames > 0) {
            run.deadFrames--;
            continue;
        }
        NSTimeInterval rest = 0;
        if ([run advanceOn:node by:nodeDt leftover:&rest]) {
            run.removed = YES;
            if (run.completion) {
                run.completion();
            }
        }
    }
    revenant_compact(state);
}

void RevenantSKStepActions(SKScene *scene, NSTimeInterval now)
{
    if (scene.paused || revenant_stepping) {
        return;
    }
    NSMutableArray<RevenantSKNodeState *> *registry = revenant_registry();
    revenant_stepping = YES;
    revenant_now = now;
    NSUInteger count = registry.count;
    for (NSUInteger index = 0; index < count && index < registry.count; index++) {
        RevenantSKNodeState *state = registry[index];
        SKNode *node = state.node;
        if (!node || !state.registered || revenant_root(node) != scene) {
            continue;
        }
        revenant_step_node(state, node, scene, now);
    }
    revenant_stepping = NO;
    for (NSUInteger index = registry.count; index-- > 0;) {
        RevenantSKNodeState *state = registry[index];
        if (!state.registered) {
            state.inRegistry = NO;
            [registry removeObjectAtIndex:index];
        }
    }
}

#if !defined(REVENANT_HOST_BUILD)

@implementation SKNode (RevenantActions)

- (void)runAction:(SKAction *)action
{
    RevenantSKRunAction(self, action, nil, nil);
}

- (void)runAction:(SKAction *)action completion:(void (^)(void))block
{
    RevenantSKRunAction(self, action, nil, block);
}

- (void)runAction:(SKAction *)action withKey:(NSString *)key
{
    RevenantSKRunAction(self, action, key, nil);
}

- (SKAction *)actionForKey:(NSString *)key
{
    return RevenantSKActionForKey(self, key);
}

- (BOOL)hasActions
{
    return RevenantSKHasActions(self);
}

- (void)removeActionForKey:(NSString *)key
{
    RevenantSKRemoveActionForKey(self, key);
}

- (void)removeAllActions
{
    RevenantSKRemoveAllActions(self);
}

@end

#endif
