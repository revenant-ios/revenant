#import "../app/revenant_check.h"
#import <GameplayKit/GameplayKit.h>

@interface RevenantNimPlayer : NSObject <GKGameModelPlayer>
@property (nonatomic, assign) NSInteger playerId;
@end

@implementation RevenantNimPlayer
@end

@interface RevenantNimMove : NSObject <GKGameModelUpdate>
@property (nonatomic, assign) NSInteger value;
@property (nonatomic, assign) NSInteger take;
@end

@implementation RevenantNimMove
@end

@interface RevenantNim : NSObject <GKGameModel>
@property (nonatomic, assign) NSInteger stones;
@property (nonatomic, assign) NSInteger active;
@property (nonatomic, strong) NSArray *players;
@end

@implementation RevenantNim

- (instancetype)initWithStones:(NSInteger)stones
{
    self = [super init];
    if (self) {
        RevenantNimPlayer *first = [[RevenantNimPlayer alloc] init];
        first.playerId = 0;
        RevenantNimPlayer *second = [[RevenantNimPlayer alloc] init];
        second.playerId = 1;
        _players = @[first, second];
        _stones = stones;
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone
{
    RevenantNim *copy = [[RevenantNim allocWithZone:zone] initWithStones:self.stones];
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
        RevenantNimMove *move = [[RevenantNimMove alloc] init];
        move.take = take;
        [moves addObject:move];
    }
    return moves;
}

- (void)applyGameModelUpdate:(id<GKGameModelUpdate>)update
{
    self.stones -= ((RevenantNimMove *)update).take;
    self.active = 1 - self.active;
}

- (void)unapplyGameModelUpdate:(id<GKGameModelUpdate>)update
{
    self.stones += ((RevenantNimMove *)update).take;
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

REVENANT_CASE(gameplaykit_classes)
{
    GKAgent2D *walker = [[GKAgent2D alloc] init];
    GKAgent2D *beacon = [[GKAgent2D alloc] init];
    beacon.position = (vector_float2){0.0f, 10.0f};
    walker.maxSpeed = 2.0f;
    walker.maxAcceleration = 2.0f;
    walker.behavior = [GKBehavior behaviorWithGoal:[GKGoal goalToSeekAgent:beacon] weight:1.0f];
    [walker updateWithDeltaTime:1.0];
    BOOL moved = walker.position.y > 0.0f && walker.speed <= walker.maxSpeed + 1e-4f;
    revenant_expect_true(@"a seek agent moves toward its target and stays within maxSpeed", moved != (BOOL)negative,
                         [NSString stringWithFormat:@"position (%.3f, %.3f), speed %.3f", walker.position.x, walker.position.y, walker.speed]);

    GKCompositeBehavior *composite = [GKCompositeBehavior behaviorWithBehaviors:@[walker.behavior]];
    revenant_expect_true(@"a composite behaviour holds its behaviour at weight 1", composite.behaviorCount == 1 && [composite weightForBehavior:walker.behavior] == 1.0f,
                         [NSString stringWithFormat:@"count %ld", (long)composite.behaviorCount]);

    NSArray *examples = @[@[@20, @8], @[@15, @14], @[@30, @2], @[@5, @20]];
    NSArray *actions = @[@"jump", @"roll", @"jump", @"roll"];
    GKDecisionTree *tree = [[GKDecisionTree alloc] initWithExamples:examples actions:actions attributes:@[@"distance", @"height"]];
    BOOL learned = YES;
    for (NSUInteger row = 0; row < [examples count]; row++) {
        id action = [tree findActionForAnswers:@{@"distance": examples[row][0], @"height": examples[row][1]}];
        learned = learned && [action isEqual:actions[row]];
    }
    revenant_expect_true(@"a learned decision tree answers its own examples", learned != (BOOL)negative, @"the four examples");

    RevenantNim *nim = [[RevenantNim alloc] initWithStones:4];
    GKMinmaxStrategist *minmax = [[GKMinmaxStrategist alloc] init];
    minmax.maxLookAheadDepth = 10;
    minmax.gameModel = nim;
    RevenantNimMove *best = (RevenantNimMove *)[minmax bestMoveForPlayer:nim.players[0]];
    revenant_expect_true(@"minmax takes one stone from four", (best.take == 1) != (BOOL)negative,
                         [NSString stringWithFormat:@"take %ld", (long)best.take]);

    GKNoise *checker = [GKNoise noiseWithNoiseSource:[GKCheckerboardNoiseSource checkerboardNoiseWithSquareSize:1.0]];
    BOOL checkerOK = [checker valueAtPosition:(vector_float2){0.5f, 0.5f}] == 1.0f && [checker valueAtPosition:(vector_float2){1.5f, 0.5f}] == -1.0f;
    revenant_expect_true(@"a checkerboard noise takes the parity of its squares", checkerOK != (BOOL)negative, @"two samples");

    GKNoiseMap *grid = [GKNoiseMap noiseMapWithNoise:checker size:(vector_double2){4.0, 4.0} origin:(vector_double2){0.0, 0.0} sampleCount:(vector_int2){4, 4} seamless:NO];
    BOOL mapOK = [grid valueAtPosition:(vector_int2){1, 0}] == -1.0f && [grid valueAtPosition:(vector_int2){9, 9}] == [grid valueAtPosition:(vector_int2){3, 3}];
    revenant_expect_true(@"a noise map samples from its origin to its end point and clamps its indices", mapOK != (BOOL)negative, @"grid samples");

    GKScene *scene = [[GKScene alloc] init];
    [scene addEntity:[GKEntity entity]];
    revenant_expect_true(@"a scene holds the entities added to it", (scene.entities.count == 1) != (BOOL)negative,
                         [NSString stringWithFormat:@"%lu entities", (unsigned long)scene.entities.count]);
}
