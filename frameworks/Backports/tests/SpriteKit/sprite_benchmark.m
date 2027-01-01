#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <SpriteKit/SpriteKit.h>
#import <mach/mach.h>
#include <sys/resource.h>

static const double RevenantSpriteBenchSeconds = 10;
static const NSUInteger RevenantSpriteBenchCounts[] = {100, 300, 1000};

static double RevenantSpriteBenchCPUSeconds(void)
{
    struct rusage usage;
    getrusage(RUSAGE_SELF, &usage);
    return (usage.ru_utime.tv_sec + usage.ru_stime.tv_sec) + (usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1e6;
}

static double RevenantSpriteBenchResidentMegabytes(void)
{
    mach_task_basic_info_data_t info;
    mach_msg_type_number_t count = MACH_TASK_BASIC_INFO_COUNT;
    if (task_info(mach_task_self(), MACH_TASK_BASIC_INFO, (task_info_t)&info, &count) != KERN_SUCCESS) {
        return -1;
    }
    return info.resident_size / (1024.0 * 1024.0);
}

@interface RevenantSpriteBenchScene : SKScene
@property (nonatomic) NSUInteger frames;
@property (nonatomic) NSMutableArray *sprites;
@property (nonatomic) NSMutableArray *velocities;
@end

@implementation RevenantSpriteBenchScene

- (void)update:(NSTimeInterval)currentTime
{
    for (NSUInteger index = 0; index < self.sprites.count; index++) {
        SKNode *sprite = self.sprites[index];
        CGPoint velocity = [self.velocities[index] CGPointValue];
        CGPoint position = sprite.position;
        position.x += velocity.x;
        position.y += velocity.y;
        if (position.x < 0 || position.x > self.size.width) {
            velocity.x = -velocity.x;
            self.velocities[index] = [NSValue valueWithCGPoint:velocity];
        }
        if (position.y < 0 || position.y > self.size.height) {
            velocity.y = -velocity.y;
            self.velocities[index] = [NSValue valueWithCGPoint:velocity];
        }
        sprite.position = position;
    }
    self.frames++;
}

@end

@interface RevenantSpriteBenchDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) SKView *view;
@property (nonatomic) NSUInteger index;
@end

@implementation RevenantSpriteBenchDelegate

static SKTexture *RevenantSpriteBenchTexture(void)
{
    unsigned char bytes[8 * 8 * 4];
    for (int i = 0; i < 64; i++) {
        bytes[i * 4] = (i * 37) & 255;
        bytes[i * 4 + 1] = (i * 91) & 255;
        bytes[i * 4 + 2] = (i * 53 + 7) & 255;
        bytes[i * 4 + 3] = 255;
    }
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(bytes, 8, 8, 8, 32, space, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrderDefault);
    CGImageRef image = CGBitmapContextCreateImage(context);
    SKTexture *texture = [SKTexture textureWithCGImage:image];
    CGImageRelease(image);
    CGContextRelease(context);
    CGColorSpaceRelease(space);
    return texture;
}

- (void)runCount:(NSUInteger)count
{
    RevenantSpriteBenchScene *scene = [RevenantSpriteBenchScene sceneWithSize:CGSizeMake(320, 480)];
    scene.scaleMode = SKSceneScaleModeAspectFill;
    scene.backgroundColor = [UIColor blackColor];
    scene.sprites = [NSMutableArray arrayWithCapacity:count];
    scene.velocities = [NSMutableArray arrayWithCapacity:count];
    SKTexture *texture = RevenantSpriteBenchTexture();
    for (NSUInteger index = 0; index < count; index++) {
        SKSpriteNode *sprite = index % 2 == 0 ? [SKSpriteNode spriteNodeWithTexture:texture size:CGSizeMake(16, 16)]
                                              : [SKSpriteNode spriteNodeWithColor:[UIColor colorWithHue:(index % 16) / 16.0 saturation:1 brightness:1 alpha:1] size:CGSizeMake(12, 12)];
        sprite.position = CGPointMake((index * 37) % 320, (index * 53) % 480);
        sprite.zPosition = index % 7;
        [scene addChild:sprite];
        [scene.sprites addObject:sprite];
        CGFloat angle = index * 0.618;
        [scene.velocities addObject:[NSValue valueWithCGPoint:CGPointMake(cos(angle) * 2.5, sin(angle) * 2.5)]];
    }
    [self.view presentScene:scene];
    [scene.view setPaused:NO];
    double memoryBefore = RevenantSpriteBenchResidentMegabytes();
    double cpuStart = RevenantSpriteBenchCPUSeconds();
    CFTimeInterval wallStart = CACurrentMediaTime();
    NSString *label = [NSString stringWithFormat:@"%lu sprites", (unsigned long)count];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(RevenantSpriteBenchSeconds * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self report:scene label:label memoryBefore:memoryBefore cpuStart:cpuStart wallStart:wallStart];
    });
}

- (void)report:(RevenantSpriteBenchScene *)scene label:(NSString *)label memoryBefore:(double)memoryBefore cpuStart:(double)cpuStart wallStart:(CFTimeInterval)wallStart
{
    CFTimeInterval wall = CACurrentMediaTime() - wallStart;
    double cpu = RevenantSpriteBenchCPUSeconds() - cpuStart;
    NSUInteger frames = scene.frames ?: 1;
    printf("SPRITE_BENCH %s: frames %lu, fps %.1f, cpu ms per frame %.2f, resident MB before %.1f after %.1f\n",
           label.UTF8String, (unsigned long)frames, frames / wall, cpu * 1000 / frames, memoryBefore, RevenantSpriteBenchResidentMegabytes());
    [self.view presentScene:nil];
    self.index++;
    if (self.index < sizeof(RevenantSpriteBenchCounts) / sizeof(RevenantSpriteBenchCounts[0])) {
        [self runCount:RevenantSpriteBenchCounts[self.index]];
    } else {
        printf("SPRITE_BENCH done\n");
    }
}

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options
{
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    UIViewController *controller = [[UIViewController alloc] init];
    self.view = [[SKView alloc] initWithFrame:self.window.bounds];
    controller.view = self.view;
    self.window.rootViewController = controller;
    [self.window makeKeyAndVisible];
    [self runCount:RevenantSpriteBenchCounts[0]];
    return YES;
}

@end

int main(int argc, char *argv[])
{
    setlinebuf(stdout);
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([RevenantSpriteBenchDelegate class]));
    }
}
