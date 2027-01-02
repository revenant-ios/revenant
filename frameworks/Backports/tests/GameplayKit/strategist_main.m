#import <Foundation/Foundation.h>
#import <GameplayKit/GameplayKit.h>

@interface NimPlayer : NSObject <GKGameModelPlayer>
@property (nonatomic, assign) NSInteger playerId;
@end

@implementation NimPlayer
@end

@interface NimMove : NSObject <GKGameModelUpdate>
@property (nonatomic, assign) NSInteger value;
@property (nonatomic, assign) NSInteger take;
@end

@implementation NimMove
@end

@interface Nim : NSObject <GKGameModel>
@property (nonatomic, assign) NSInteger stones;
@property (nonatomic, assign) NSInteger active;
@property (nonatomic, strong) NSArray *players;
@end

@implementation Nim

- (instancetype)initWithStones:(NSInteger)stones
{
    self = [super init];
    if (self) {
        NimPlayer *first = [[NimPlayer alloc] init];
        first.playerId = 0;
        NimPlayer *second = [[NimPlayer alloc] init];
        second.playerId = 1;
        _players = @[first, second];
        _stones = stones;
        _active = 0;
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone
{
    Nim *copy = [[Nim allocWithZone:zone] initWithStones:self.stones];
    copy.active = self.active;
    return copy;
}

- (id<GKGameModelPlayer>)activePlayer
{
    return self.stones > 0 ? self.players[(NSUInteger)self.active] : nil;
}

- (void)setGameModel:(id<GKGameModel>)gameModel
{
    self.stones = ((Nim *)gameModel).stones;
    self.active = ((Nim *)gameModel).active;
}

- (NSArray *)gameModelUpdatesForPlayer:(id<GKGameModelPlayer>)player
{
    NSMutableArray *moves = [NSMutableArray array];
    for (NSInteger take = 1; take <= 2 && take <= self.stones; take++) {
        NimMove *move = [[NimMove alloc] init];
        move.take = take;
        [moves addObject:move];
    }
    return moves;
}

- (void)applyGameModelUpdate:(id<GKGameModelUpdate>)update
{
    self.stones -= ((NimMove *)update).take;
    self.active = 1 - self.active;
}

- (void)unapplyGameModelUpdate:(id<GKGameModelUpdate>)update
{
    self.stones += ((NimMove *)update).take;
    self.active = 1 - self.active;
}

- (NSInteger)scoreForPlayer:(id<GKGameModelPlayer>)player
{
    return 0;
}

- (BOOL)isWinForPlayer:(id<GKGameModelPlayer>)player
{
    return self.stones == 0 && self.active != (NSInteger)player.playerId;
}

- (BOOL)isLossForPlayer:(id<GKGameModelPlayer>)player
{
    return self.stones == 0 && self.active == (NSInteger)player.playerId;
}

@end

@interface BareGame : NSObject <GKGameModel>
@property (nonatomic, assign) NSInteger stones;
@property (nonatomic, assign) NSInteger active;
@property (nonatomic, strong) NSArray *players;
@end

@implementation BareGame

- (instancetype)initWithStones:(NSInteger)stones
{
    self = [super init];
    if (self) {
        NimPlayer *first = [[NimPlayer alloc] init];
        first.playerId = 0;
        NimPlayer *second = [[NimPlayer alloc] init];
        second.playerId = 1;
        _players = @[first, second];
        _stones = stones;
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone
{
    BareGame *copy = [[BareGame allocWithZone:zone] initWithStones:self.stones];
    copy.active = self.active;
    return copy;
}

- (id<GKGameModelPlayer>)activePlayer
{
    return self.stones > 0 ? self.players[(NSUInteger)self.active] : nil;
}

- (NSArray *)gameModelUpdatesForPlayer:(id<GKGameModelPlayer>)player
{
    NSMutableArray *moves = [NSMutableArray array];
    for (NSInteger take = 1; take <= 2 && take <= self.stones; take++) {
        NimMove *move = [[NimMove alloc] init];
        move.take = take;
        [moves addObject:move];
    }
    return moves;
}

- (void)applyGameModelUpdate:(id<GKGameModelUpdate>)update
{
    self.stones -= ((NimMove *)update).take;
    self.active = 1 - self.active;
}

- (void)unapplyGameModelUpdate:(id<GKGameModelUpdate>)update
{
    self.stones += ((NimMove *)update).take;
    self.active = 1 - self.active;
}

- (BOOL)isWinForPlayer:(id<GKGameModelPlayer>)player
{
    return self.stones == 0 && self.active != (NSInteger)player.playerId;
}

- (BOOL)isLossForPlayer:(id<GKGameModelPlayer>)player
{
    return self.stones == 0 && self.active == (NSInteger)player.playerId;
}

@end

int main(void)

{
    @autoreleasepool {
        GKMinmaxStrategist *minmax = [[GKMinmaxStrategist alloc] init];
        printf("minmax default depth %ld random source %d\n", (long)minmax.maxLookAheadDepth, minmax.randomSource != nil);
        minmax.maxLookAheadDepth = 10;
        for (NSInteger stones = 1; stones <= 7; stones++) {
            Nim *game = [[Nim alloc] initWithStones:stones];
            minmax.gameModel = game;
            NimMove *best = (NimMove *)[minmax bestMoveForPlayer:game.players[0]];
            printf("minmax depth10 stones %ld take %ld value %ld\n", (long)stones, (long)best.take, (long)best.value);
        }
        minmax.maxLookAheadDepth = 1;
        for (NSInteger stones = 1; stones <= 4; stones++) {
            Nim *game = [[Nim alloc] initWithStones:stones];
            minmax.gameModel = game;
            NimMove *best = (NimMove *)[minmax bestMoveForPlayer:game.players[0]];
            printf("minmax depth1 stones %ld take %ld\n", (long)stones, (long)best.take);
        }
        Nim *game = [[Nim alloc] initWithStones:4];
        minmax.maxLookAheadDepth = 10;
        minmax.gameModel = game;
        NimMove *random = (NimMove *)[minmax randomMoveForPlayer:game.players[0] fromNumberOfBestMoves:2];
        printf("random move without source take %ld\n", (long)random.take);
        printf("invalid player -> %s\n", [minmax bestMoveForPlayer:[[NimPlayer alloc] init]] ? "move" : "nil");
        Nim *empty = [[Nim alloc] initWithStones:0];
        minmax.gameModel = empty;
        printf("no moves -> %s\n", [minmax bestMoveForPlayer:empty.players[0]] ? "move" : "nil");
        minmax.gameModel = nil;
        printf("no model -> %s\n", [minmax bestMoveForPlayer:game.players[0]] ? "move" : "nil");

        GKMonteCarloStrategist *monteCarlo = [[GKMonteCarloStrategist alloc] init];
        printf("monte carlo defaults budget %lu exploration %lu random source %d\n", (unsigned long)monteCarlo.budget, (unsigned long)monteCarlo.explorationParameter, monteCarlo.randomSource != nil);
        monteCarlo.budget = 3000;
        monteCarlo.explorationParameter = 1;
        NSInteger winning[] = {4, 5, 7};
        NSInteger expectedTake[] = {1, 2, 1};
        for (int index = 0; index < 3; index++) {
            Nim *position = [[Nim alloc] initWithStones:winning[index]];
            monteCarlo.gameModel = position;
            NimMove *move = (NimMove *)[monteCarlo bestMoveForActivePlayer];
            printf("monte carlo stones %ld finds the winning take %d\n", (long)winning[index], move.take == expectedTake[index]);
        }
        Nim *live = [[Nim alloc] initWithStones:4];
        GKMinmaxStrategist *checked = [[GKMinmaxStrategist alloc] init];
        checked.maxLookAheadDepth = 6;
        checked.gameModel = live;
        [checked bestMoveForPlayer:live.players[0]];
        printf("live model after search stones %ld active %ld\n", (long)live.stones, (long)live.active);
        BareGame *bare = [[BareGame alloc] initWithStones:4];
        GKMinmaxStrategist *scoreless = [[GKMinmaxStrategist alloc] init];
        scoreless.gameModel = bare;
        printf("minmax without scoreForPlayer -> %s\n", [scoreless bestMoveForPlayer:bare.players[0]] ? "move" : "nil");
        GKMonteCarloStrategist *plain = [[GKMonteCarloStrategist alloc] init];
        plain.budget = 50;
        plain.gameModel = bare;
        printf("monte carlo without scoreForPlayer -> %s\n", [plain bestMoveForActivePlayer] ? "move" : "nil");
    }
    return 0;
}
