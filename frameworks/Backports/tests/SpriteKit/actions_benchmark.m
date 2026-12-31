#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <SpriteKit/SpriteKit.h>

static const NSUInteger RevenantBenchFrames = 300;

@interface RevenantActionBenchScene : SKScene
@property (nonatomic) CFTimeInterval frameStart;
@property (nonatomic) double totalSeconds;
@property (nonatomic) double worstSeconds;
@property (nonatomic) NSUInteger frameCount;
@end

@implementation RevenantActionBenchScene

- (void)update:(NSTimeInterval)currentTime
{
    self.frameStart = CACurrentMediaTime();
}

- (void)didEvaluateActions
{
    double seconds = CACurrentMediaTime() - self.frameStart;
    self.totalSeconds += seconds;
    self.worstSeconds = MAX(self.worstSeconds, seconds);
    self.frameCount++;
}

@end

@interface RevenantActionBenchDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) SKView *view;
@property (nonatomic) NSUInteger scenario;
@end

@implementation RevenantActionBenchDelegate

static SKNode *revenant_bench_node(SKScene *scene, NSUInteger index)
{
    SKNode *node = [SKNode node];
    node.position = CGPointMake(index % 25 * 12, index / 25 * 12);
    [scene addChild:node];
    return node;
}

- (void)runScenario:(NSUInteger)scenario
{
    RevenantActionBenchScene *scene = [RevenantActionBenchScene sceneWithSize:CGSizeMake(320, 480)];
    NSString *name = nil;
    if (scenario == 0) {
        name = @"empty";
    } else if (scenario == 1) {
        name = @"500 idle nodes";
        for (NSUInteger index = 0; index < 500; index++) {
            revenant_bench_node(scene, index);
        }
    } else {
        name = @"500 nodes with a repeating group";
        for (NSUInteger index = 0; index < 500; index++) {
            SKNode *node = revenant_bench_node(scene, index);
            SKAction *move = [SKAction moveByX:4 y:0 duration:0.5];
            SKAction *spin = [SKAction rotateByAngle:M_PI duration:0.5];
            [node runAction:[SKAction repeatActionForever:[SKAction group:@[move, spin]]]];
        }
    }
    scene.frameCount = 0;
    scene.totalSeconds = 0;
    scene.worstSeconds = 0;
    [self.view presentScene:scene];
    self.scenario = scenario;
    NSString *label = name;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        NSUInteger frames = scene.frameCount ?: 1;
        printf("ACTIONS_BENCH %s: %lu frames, mean %.1f us, worst %.1f us\n", label.UTF8String, (unsigned long)frames, scene.totalSeconds / frames * 1e6, scene.worstSeconds * 1e6);
        [self.view presentScene:nil];
        if (scenario < 2) {
            [self runScenario:scenario + 1];
        }
    });
}

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options
{
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    UIViewController *controller = [[UIViewController alloc] init];
    self.view = [[SKView alloc] initWithFrame:self.window.bounds];
    controller.view = self.view;
    self.window.rootViewController = controller;
    [self.window makeKeyAndVisible];
    [self runScenario:0];
    return YES;
}

@end

int main(int argc, char *argv[])
{
    setlinebuf(stdout);
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([RevenantActionBenchDelegate class]));
    }
}
