#import "RevenantGK.h"

static NSInteger RevenantGKTerminalScore(id<GKGameModel> model, id<GKGameModelPlayer> root)
{
    if ([model respondsToSelector:@selector(isWinForPlayer:)] && [model isWinForPlayer:root]) {
        return GKGameModelMaxScore;
    }
    if ([model respondsToSelector:@selector(isLossForPlayer:)] && [model isLossForPlayer:root]) {
        return GKGameModelMinScore;
    }
    if ([model respondsToSelector:@selector(scoreForPlayer:)]) {
        return [model scoreForPlayer:root];
    }
    return 0;
}

static NSInteger RevenantGKSearch(id<GKGameModel> model, NSInteger depth, id<GKGameModelPlayer> root, BOOL canUnapply)
{
    id<GKGameModelPlayer> active = model.activePlayer;
    NSArray *updates = active ? [model gameModelUpdatesForPlayer:active] : nil;
    if (depth <= 0 || [updates count] == 0) {
        return RevenantGKTerminalScore(model, root);
    }
    BOOL maximise = active.playerId == root.playerId;
    NSInteger best = maximise ? GKGameModelMinScore - 1 : GKGameModelMaxScore + 1;
    for (id<GKGameModelUpdate> update in updates) {
        NSInteger value;
        if (canUnapply) {
            [model applyGameModelUpdate:update];
            value = RevenantGKSearch(model, depth - 1, root, canUnapply);
            [model unapplyGameModelUpdate:update];
        } else {
            id<GKGameModel> child = [model copyWithZone:nil];
            [child applyGameModelUpdate:update];
            value = RevenantGKSearch(child, depth - 1, root, canUnapply);
        }
        if (maximise ? value > best : value < best) {
            best = value;
        }
    }
    return best;
}

@implementation GKMinmaxStrategist {
    id<GKGameModel> _gameModel;
    id<GKRandom> _randomSource;
    NSInteger _maxLookAheadDepth;
}

- (instancetype)init
{
    self = [super init];
    if (self) {
        _maxLookAheadDepth = 1;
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

- (NSInteger)maxLookAheadDepth
{
    return _maxLookAheadDepth;
}

- (void)setMaxLookAheadDepth:(NSInteger)maxLookAheadDepth
{
    _maxLookAheadDepth = maxLookAheadDepth;
}

- (NSArray<id<GKGameModelUpdate>> *)revenant_scoredMovesForPlayer:(id<GKGameModelPlayer>)player
{
    NSMutableArray *scored = [NSMutableArray array];
    if (!_gameModel || !player) {
        return scored;
    }
    if (![[_gameModel players] containsObject:player]) {
        return scored;
    }
    NSArray *updates = [_gameModel gameModelUpdatesForPlayer:player];
    BOOL canUnapply = [_gameModel respondsToSelector:@selector(unapplyGameModelUpdate:)];
    id<GKGameModel> search = canUnapply ? _gameModel : [_gameModel copyWithZone:nil];
    for (id<GKGameModelUpdate> update in updates) {
        NSInteger value;
        if (canUnapply) {
            [search applyGameModelUpdate:update];
            value = RevenantGKSearch(search, _maxLookAheadDepth - 1, player, canUnapply);
            [search unapplyGameModelUpdate:update];
        } else {
            id<GKGameModel> child = [search copyWithZone:nil];
            [child applyGameModelUpdate:update];
            value = RevenantGKSearch(child, _maxLookAheadDepth - 1, player, canUnapply);
        }
        update.value = value;
        [scored addObject:update];
    }
    return scored;
}

- (id<GKGameModelUpdate>)bestMoveForActivePlayer
{
    return [self bestMoveForPlayer:_gameModel.activePlayer];
}

- (id<GKGameModelUpdate>)bestMoveForPlayer:(id<GKGameModelPlayer>)player
{
    NSArray *scored = [self revenant_scoredMovesForPlayer:player];
    if ([scored count] == 0) {
        return nil;
    }
    NSInteger best = GKGameModelMinScore - 1;
    NSMutableArray *ties = [NSMutableArray array];
    for (id<GKGameModelUpdate> update in scored) {
        if (update.value > best) {
            best = update.value;
            [ties removeAllObjects];
        }
        if (update.value == best) {
            [ties addObject:update];
        }
    }
    if (_randomSource && [ties count] > 1) {
        return ties[[_randomSource nextIntWithUpperBound:[ties count]]];
    }
    return ties[0];
}

- (id<GKGameModelUpdate>)randomMoveForPlayer:(id<GKGameModelPlayer>)player fromNumberOfBestMoves:(NSInteger)numMovesToConsider
{
    NSArray *scored = [self revenant_scoredMovesForPlayer:player];
    if ([scored count] == 0) {
        return nil;
    }
    NSMutableArray *remaining = [scored mutableCopy];
    NSUInteger limit = numMovesToConsider > 0 ? (NSUInteger)numMovesToConsider : 1;
    if (limit > [remaining count]) {
        limit = [remaining count];
    }
    NSMutableArray *candidates = [NSMutableArray array];
    for (NSUInteger taken = 0; taken < limit; taken++) {
        NSUInteger pick = 0;
        for (NSUInteger index = 1; index < [remaining count]; index++) {
            if (((id<GKGameModelUpdate>)remaining[index]).value > ((id<GKGameModelUpdate>)remaining[pick]).value) {
                pick = index;
            }
        }
        [candidates addObject:remaining[pick]];
        [remaining removeObjectAtIndex:pick];
    }
    if (!_randomSource || [candidates count] == 1) {
        return candidates[0];
    }
    return candidates[[_randomSource nextIntWithUpperBound:[candidates count]]];
}

@end
