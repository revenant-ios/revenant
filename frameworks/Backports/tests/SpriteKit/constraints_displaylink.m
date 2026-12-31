#import <UIKit/UIKit.h>
#import <SpriteKit/SpriteKit.h>

@interface RevenantConstraintCheckScene : SKScene
@property (nonatomic) NSUInteger frames;
@end

@implementation RevenantConstraintCheckScene

- (void)didApplyConstraints
{
    self.frames++;
    if (self.frames != 2) {
        return;
    }
    SKNode *clamp = [self childNodeWithName:@"clamp"];
    SKNode *distance = [self childNodeWithName:@"distance"];
    SKNode *orient = [self childNodeWithName:@"orient"];
    SKNode *parented = [[self childNodeWithName:@"parent"] childNodeWithName:@"parented"];
    printf("CONSTRAINT_CHECK clamp %.6f %.6f (expect 3.000000 7.000000)\n", clamp.position.x, clamp.position.y);
    printf("CONSTRAINT_CHECK distance %.6f %.6f (expect 20.370361 2.696299)\n", distance.position.x, distance.position.y);
    printf("CONSTRAINT_CHECK orient %.6f (expect -0.273009)\n", orient.zRotation);
    printf("CONSTRAINT_CHECK parented %.6f %.6f (expect 10.938169 4.228854)\n", parented.position.x, parented.position.y);
}

@end

@interface RevenantConstraintCheckDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation RevenantConstraintCheckDelegate

static SKNode *revenant_check_node(SKNode *parent, NSString *name, CGPoint position)
{
    SKNode *node = [SKNode node];
    node.name = name;
    node.position = position;
    [parent addChild:node];
    return node;
}

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options
{
    RevenantConstraintCheckScene *scene = [RevenantConstraintCheckScene sceneWithSize:CGSizeMake(320, 480)];
    SKNode *clamp = revenant_check_node(scene, @"clamp", CGPointMake(5, 7));
    clamp.constraints = @[[SKConstraint positionX:[SKRange rangeWithLowerLimit:0 upperLimit:3]]];
    SKNode *target = revenant_check_node(scene, @"target", CGPointMake(30, 0));
    SKNode *distance = revenant_check_node(scene, @"distance", CGPointMake(5, 7));
    distance.constraints = @[[SKConstraint distance:[SKRange rangeWithLowerLimit:0 upperLimit:10] toNode:target]];
    SKNode *orient = revenant_check_node(scene, @"orient", CGPointMake(5, 7));
    orient.constraints = @[[SKConstraint orientToNode:target offset:[SKRange rangeWithConstantValue:0]]];
    SKNode *parent = revenant_check_node(scene, @"parent", CGPointMake(10, 0));
    SKNode *parented = revenant_check_node(parent, @"parented", CGPointMake(5, 7));
    parented.constraints = @[[SKConstraint distance:[SKRange rangeWithLowerLimit:0 upperLimit:10] toNode:target]];

    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    UIViewController *controller = [[UIViewController alloc] init];
    SKView *view = [[SKView alloc] initWithFrame:self.window.bounds];
    controller.view = view;
    self.window.rootViewController = controller;
    [self.window makeKeyAndVisible];
    [view presentScene:scene];
    return YES;
}

@end

int main(int argc, char *argv[])
{
    setlinebuf(stdout);
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([RevenantConstraintCheckDelegate class]));
    }
}
