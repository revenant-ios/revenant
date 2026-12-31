#if defined(REVENANT_HOST_BUILD)
#define SKAction RevenantSKAction
#endif

#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <SpriteKit/SpriteKit.h>
#import "RevenantSKActions.h"

static char RevenantSKNodeStateKey;
static BOOL revenant_stepping = NO;

@interface RevenantSKNodeState : NSObject {
@package
    __unsafe_unretained SKNode *_node;
    NSMutableArray<RevenantSKActionRun *> *_runs;
    CFArrayRef _runList;
    NSTimeInterval _lastTime;
    BOOL _hasLastTime;
    BOOL _registered;
    BOOL _listed;
    NSUInteger _slot;
}
@end

static struct {
    __unsafe_unretained RevenantSKNodeState **slots;
    NSUInteger count;
    NSUInteger capacity;
} revenant_registry;

static void revenant_registry_compact(void)
{
    NSUInteger kept = 0;
    for (NSUInteger index = 0; index < revenant_registry.count; index++) {
        __unsafe_unretained RevenantSKNodeState *state = revenant_registry.slots[index];
        if (!state) {
            continue;
        }
        if (!state->_registered) {
            state->_listed = NO;
            continue;
        }
        state->_slot = kept;
        revenant_registry.slots[kept++] = state;
    }
    revenant_registry.count = kept;
}

static void revenant_registry_add(__unsafe_unretained RevenantSKNodeState *state)
{
    BOOL compacted = revenant_registry.count == revenant_registry.capacity && !revenant_stepping;
    if (compacted) {
        revenant_registry_compact();
    }
    if (revenant_registry.count == revenant_registry.capacity || (revenant_registry.count * 2 > revenant_registry.capacity && compacted)) {
        NSUInteger capacity = MAX(revenant_registry.capacity * 2, (NSUInteger)64);
        revenant_registry.slots = (__unsafe_unretained RevenantSKNodeState **)reallocf(revenant_registry.slots, capacity * sizeof(*revenant_registry.slots));
        revenant_registry.capacity = capacity;
    }
    state->_listed = YES;
    state->_slot = revenant_registry.count;
    revenant_registry.slots[revenant_registry.count++] = state;
}

@implementation RevenantSKNodeState

- (void)dealloc
{
    if (_listed) {
        revenant_registry.slots[_slot] = nil;
    }
}

@end

static RevenantSKNodeState *revenant_state(SKNode *node, BOOL create)
{
    RevenantSKNodeState *state = objc_getAssociatedObject(node, &RevenantSKNodeStateKey);
    if (!state && create) {
        state = [[RevenantSKNodeState alloc] init];
        state->_node = node;
        state->_runs = [NSMutableArray array];
        state->_runList = (__bridge CFArrayRef)state->_runs;
        objc_setAssociatedObject(node, &RevenantSKNodeStateKey, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return state;
}

static void revenant_register(RevenantSKNodeState *state)
{
    if (state->_registered) {
        return;
    }
    state->_registered = YES;
    state->_hasLastTime = NO;
    if (!state->_listed) {
        revenant_registry_add(state);
    }
}

static void revenant_unregister(__unsafe_unretained RevenantSKNodeState *state)
{
    state->_registered = NO;
    state->_hasLastTime = NO;
}

static RevenantSKActionRun *revenant_run_with_key(RevenantSKNodeState *state, NSString *key)
{
    if (!key) {
        return nil;
    }
    for (RevenantSKActionRun *run in state->_runs) {
        if (!run->_removed && [run->_key isEqualToString:key]) {
            return run;
        }
    }
    return nil;
}

static void revenant_drop(RevenantSKNodeState *state, RevenantSKActionRun *run)
{
    run->_removed = YES;
    if (!revenant_stepping) {
        [state->_runs removeObject:run];
        if (state->_runs.count == 0) {
            revenant_unregister(state);
        }
    }
}

static void revenant_compact(__unsafe_unretained RevenantSKNodeState *state)
{
    NSMutableArray<RevenantSKActionRun *> *runs = state->_runs;
    for (NSUInteger index = runs.count; index-- > 0;) {
        if (runs[index]->_removed) {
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
    [state->_runs addObject:[[RevenantSKActionRun alloc] initWithAction:action key:key completion:completion]];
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
    for (RevenantSKActionRun *run in state->_runs) {
        run->_removed = YES;
    }
    if (!revenant_stepping) {
        [state->_runs removeAllObjects];
    }
    revenant_unregister(state);
}

SKAction *RevenantSKActionForKey(SKNode *node, NSString *key)
{
    RevenantSKNodeState *state = revenant_state(node, NO);
    RevenantSKActionRun *run = state ? revenant_run_with_key(state, key) : nil;
    return run ? run->_action : nil;
}

BOOL RevenantSKHasActions(SKNode *node)
{
    RevenantSKNodeState *state = revenant_state(node, NO);
    if (!state) {
        return NO;
    }
    for (RevenantSKActionRun *run in state->_runs) {
        if (!run->_removed) {
            return YES;
        }
    }
    return NO;
}

#if defined(REVENANT_HOST_BUILD)

BOOL RevenantSKFindScene(__unsafe_unretained SKNode *node, __unsafe_unretained SKScene *scene, BOOL *paused, BOOL *frozen)
{
    SKNode *root = node;
    *paused = node.paused;
    *frozen = NO;
    while (root.parent) {
        root = root.parent;
        *paused = *paused || root.paused;
        *frozen = *frozen || root.speed != 1;
    }
    return root == scene;
}

#endif

static void revenant_step_node(__unsafe_unretained RevenantSKNodeState *state, __unsafe_unretained SKNode *node, BOOL paused, NSTimeInterval now)
{
    CFArrayRef runs = state->_runList;
    CFIndex started = CFArrayGetCount(runs);
    BOOL anyRunning = NO;
    for (CFIndex index = 0; index < started; index++) {
        __unsafe_unretained RevenantSKActionRun *run = (__bridge RevenantSKActionRun *)CFArrayGetValueAtIndex(runs, index);
        if (run->_removed) {
            continue;
        }
        if (paused && !run->_begun) {
            run->_begun = YES;
            run->_ignorePause = YES;
            run->_deadFrames = 2;
        }
        anyRunning = anyRunning || !paused || run->_ignorePause;
    }
    if (!anyRunning) {
        return;
    }
    NSTimeInterval dt = state->_hasLastTime ? now - state->_lastTime : 0;
    state->_lastTime = now;
    state->_hasLastTime = YES;
    NSTimeInterval nodeDt = dt * node.speed;
    BOOL ended = NO;
    for (CFIndex index = 0; index < started; index++) {
        __unsafe_unretained RevenantSKActionRun *run = (__bridge RevenantSKActionRun *)CFArrayGetValueAtIndex(runs, index);
        if (run->_removed) {
            ended = YES;
            continue;
        }
        if (paused && !run->_ignorePause) {
            continue;
        }
        run->_begun = YES;
        if (run->_deadFrames > 0) {
            run->_deadFrames--;
            continue;
        }
        if (RevenantSKAdvanceRun(run, node, nodeDt)) {
            run->_removed = YES;
            if (run->_completion) {
                run->_completion();
            }
        }
        ended = ended || run->_removed;
    }
    if (ended || !state->_registered) {
        revenant_compact(state);
    }
}

void RevenantSKStepActions(SKScene *scene, NSTimeInterval now)
{
    if (scene.paused || revenant_stepping) {
        return;
    }
    revenant_stepping = YES;
    NSUInteger count = revenant_registry.count;
    for (NSUInteger index = 0; index < count; index++) {
        __unsafe_unretained RevenantSKNodeState *state = revenant_registry.slots[index];
        if (!state || !state->_registered) {
            continue;
        }
        BOOL paused = NO;
        BOOL frozen = NO;
        if (!RevenantSKFindScene(state->_node, scene, &paused, &frozen) || frozen) {
            continue;
        }
        __attribute__((objc_precise_lifetime)) SKNode *node = state->_node;
        revenant_step_node(state, node, paused, now);
    }
    revenant_stepping = NO;
    revenant_registry_compact();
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
