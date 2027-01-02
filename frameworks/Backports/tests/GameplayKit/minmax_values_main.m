#import <Foundation/Foundation.h>
#import <GameplayKit/GameplayKit.h>
#include <time.h>

static long updates_calls = 0;

@interface BenchPlayer : NSObject <GKGameModelPlayer>
@property (nonatomic, assign) NSInteger playerId;
@end

@implementation BenchPlayer
@end

@interface BenchMove : NSObject <GKGameModelUpdate>
@property (nonatomic, assign) NSInteger value;
@property (nonatomic, assign) NSInteger take;
@end

@implementation BenchMove
@end

@interface BenchGame : NSObject <GKGameModel>
@property (nonatomic, assign) NSInteger stones;
@property (nonatomic, assign) NSInteger active;
@property (nonatomic, strong) NSArray *players;
@end

@implementation BenchGame

- (instancetype)initWithStones:(NSInteger)stones
{
    self = [super init];
    if (self) {
        BenchPlayer *first = [[BenchPlayer alloc] init];
        first.playerId = 0;
        BenchPlayer *second = [[BenchPlayer alloc] init];
        second.playerId = 1;
        _players = @[first, second];
        _stones = stones;
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone
{
    BenchGame *copy = [[BenchGame allocWithZone:zone] initWithStones:self.stones];
    copy.active = self.active;
    return copy;
}

- (id<GKGameModelPlayer>)activePlayer
{
    return self.players[(NSUInteger)self.active];
}

- (NSArray *)gameModelUpdatesForPlayer:(id<GKGameModelPlayer>)player
{
    updates_calls++;
    NSMutableArray *moves = [NSMutableArray array];
    for (NSInteger take = 1; take <= 3 && take <= self.stones; take++) {
        BenchMove *move = [[BenchMove alloc] init];
        move.take = take;
        [moves addObject:move];
    }
    return moves;
}

- (void)applyGameModelUpdate:(id<GKGameModelUpdate>)update
{
    self.stones -= ((BenchMove *)update).take;
    self.active = 1 - self.active;
}

- (void)unapplyGameModelUpdate:(id<GKGameModelUpdate>)update
{
    self.stones += ((BenchMove *)update).take;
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

int main(void)
{
    @autoreleasepool {
        NSInteger depths[] = {4, 6, 8};
        for (int d = 0; d < 3; d++) {
            for (NSInteger stones = 1; stones <= 9; stones++) {
                BenchGame *game = [[BenchGame alloc] initWithStones:stones];
                GKMinmaxStrategist *minmax = [[GKMinmaxStrategist alloc] init];
                minmax.maxLookAheadDepth = depths[d];
                minmax.gameModel = game;
                BenchMove *best = (BenchMove *)[minmax bestMoveForPlayer:game.players[0]];
                printf("depth %ld stones %ld take %ld value %ld\n", (long)depths[d], (long)stones, (long)best.take, (long)best.value);
            }
        }
    }
    return 0;
}
