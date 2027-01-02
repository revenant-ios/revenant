#import "RevenantGK.h"
#import <math.h>

@interface RevenantGKMonteCarloNode : NSObject
@property (nonatomic, strong) id<GKGameModel> model;
@property (nonatomic, strong) id<GKGameModelUpdate> move;
@property (nonatomic, weak) RevenantGKMonteCarloNode *parent;
@property (nonatomic, strong) NSMutableArray<RevenantGKMonteCarloNode *> *children;
@property (nonatomic, strong) NSMutableArray *untried;
@property (nonatomic, assign) NSUInteger visits;
@property (nonatomic, assign) double wins;
@end

@implementation RevenantGKMonteCarloNode
@synthesize model = _model, move = _move, parent = _parent, children = _children, untried = _untried, visits = _visits, wins = _wins;
@end

static id<GKGameModelPlayer> RevenantGKMCActive(id<GKGameModel> model)
{
    return model.activePlayer;
}

static BOOL RevenantGKMCTerminal(id<GKGameModel> model, id<GKGameModelPlayer> root)
{
    if ([model respondsToSelector:@selector(isWinForPlayer:)] && [model isWinForPlayer:root]) {
        return YES;
    }
    if ([model respondsToSelector:@selector(isLossForPlayer:)] && [model isLossForPlayer:root]) {
        return YES;
    }
    return NO;
}

static double RevenantGKMCResult(id<GKGameModel> model, id<GKGameModelPlayer> root)
{
    if ([model respondsToSelector:@selector(isWinForPlayer:)] && [model isWinForPlayer:root]) {
        return 1.0;
    }
    if ([model respondsToSelector:@selector(isLossForPlayer:)] && [model isLossForPlayer:root]) {
        return 0.0;
    }
    return 0.5;
}

@implementation GKMonteCarloStrategist {
    id<GKGameModel> _gameModel;
    id<GKRandom> _randomSource;
    NSUInteger _budget;
    NSUInteger _explorationParameter;
}

- (instancetype)init
{
    self = [super init];
    if (self) {
        _budget = 15;
        _explorationParameter = 4;
        _randomSource = [GKRandomSource sharedRandom];
    }
    return self;
}

- (id<GKGameModel>)gameModel
{
    return _gameModel;
}

- (void)setGameModel:(id<GKGameModel>)gameModel
{
    _gameModel = gameModel;
}

- (id<GKRandom>)randomSource
{
    return _randomSource;
}

- (void)setRandomSource:(id<GKRandom>)randomSource
{
    _randomSource = randomSource;
}

- (NSUInteger)budget
{
    return _budget;
}

- (void)setBudget:(NSUInteger)budget
{
    _budget = budget;
}

- (NSUInteger)explorationParameter
{
    return _explorationParameter;
}

- (void)setExplorationParameter:(NSUInteger)explorationParameter
{
    _explorationParameter = explorationParameter;
}

- (NSUInteger)revenant_pick:(NSUInteger)count
{
    if (count <= 1) {
        return 0;
    }
    return _randomSource ? [_randomSource nextIntWithUpperBound:count] : arc4random_uniform((uint32_t)count);
}

- (RevenantGKMonteCarloNode *)revenant_newNode:(id<GKGameModel>)model move:(id<GKGameModelUpdate>)move parent:(RevenantGKMonteCarloNode *)parent root:(id<GKGameModelPlayer>)root
{
    RevenantGKMonteCarloNode *node = [[RevenantGKMonteCarloNode alloc] init];
    node.model = model;
    node.move = move;
    node.parent = parent;
    node.children = [NSMutableArray array];
    node.untried = [NSMutableArray array];
    id<GKGameModelPlayer> active = RevenantGKMCActive(model);
    if (active && !RevenantGKMCTerminal(model, root)) {
        [node.untried addObjectsFromArray:[model gameModelUpdatesForPlayer:active] ?: @[]];
    }
    return node;
}

- (double)revenant_selectionValue:(RevenantGKMonteCarloNode *)child parentVisits:(NSUInteger)parentVisits rootIsMaximising:(BOOL)maximise
{
    double rate = child.visits > 0 ? child.wins / (double)child.visits : 0.0;
    if (!maximise) {
        rate = 1.0 - rate;
    }
    double exploration = (double)_explorationParameter * sqrt(log((double)(parentVisits > 0 ? parentVisits : 1)) / (double)(child.visits > 0 ? child.visits : 1));
    return rate + exploration;
}

- (id<GKGameModelUpdate>)bestMoveForActivePlayer
{
    if (!_gameModel) {
        return nil;
    }
    id<GKGameModelPlayer> root = RevenantGKMCActive(_gameModel);
    if (!root) {
        return nil;
    }
    if (RevenantGKMCTerminal(_gameModel, root)) {
        return nil;
    }
    NSArray *first = [_gameModel gameModelUpdatesForPlayer:root];
    if ([first count] == 0) {
        return nil;
    }
    RevenantGKMonteCarloNode *top = [self revenant_newNode:[_gameModel copyWithZone:nil] move:nil parent:nil root:root];
    for (NSUInteger iteration = 0; iteration < _budget; iteration++) {
        RevenantGKMonteCarloNode *node = top;
        while ([node.untried count] == 0 && [node.children count] > 0) {
            id<GKGameModelPlayer> active = RevenantGKMCActive(node.model);
            BOOL maximise = active.playerId == root.playerId;
            RevenantGKMonteCarloNode *chosen = nil;
            double bestValue = -INFINITY;
            for (RevenantGKMonteCarloNode *child in node.children) {
                double value = [self revenant_selectionValue:child parentVisits:node.visits rootIsMaximising:maximise];
                if (value > bestValue) {
                    bestValue = value;
                    chosen = child;
                }
            }
            node = chosen;
        }
        if ([node.untried count] > 0) {
            NSUInteger index = [self revenant_pick:[node.untried count]];
            id<GKGameModelUpdate> move = node.untried[index];
            [node.untried removeObjectAtIndex:index];
            id<GKGameModel> next = [node.model copyWithZone:nil];
            [next applyGameModelUpdate:move];
            RevenantGKMonteCarloNode *child = [self revenant_newNode:next move:move parent:node root:root];
            [node.children addObject:child];
            node = child;
        }
        id<GKGameModel> playout = [node.model copyWithZone:nil];
        NSUInteger length = 0;
        while (length < 1000 && !RevenantGKMCTerminal(playout, root)) {
            id<GKGameModelPlayer> active = RevenantGKMCActive(playout);
            NSArray *moves = active ? [playout gameModelUpdatesForPlayer:active] : nil;
            if ([moves count] == 0) {
                break;
            }
            [playout applyGameModelUpdate:moves[[self revenant_pick:[moves count]]]];
            length++;
        }
        double result = RevenantGKMCResult(playout, root);
        for (RevenantGKMonteCarloNode *walk = node; walk != nil; walk = walk.parent) {
            walk.visits += 1;
            walk.wins += result;
        }
    }
    RevenantGKMonteCarloNode *best = nil;
    for (RevenantGKMonteCarloNode *child in top.children) {
        if (!best || child.visits > best.visits) {
            best = child;
        }
    }
    if (best) {
        return best.move;
    }
    return first[0];
}

@end
