#import <UIKit/UIKit.h>

static UIWindow *window;

@interface RequestsTargetDelegate : UIResponder <UIApplicationDelegate>
@end

@implementation RequestsTargetDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options
{
    window = [[UIWindow alloc] initWithFrame:[[UIScreen mainScreen] bounds]];
    window.backgroundColor = [UIColor blueColor];
    [window makeKeyAndVisible];
    return YES;
}

@end

int main(int argc, char *argv[])
{
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([RequestsTargetDelegate class]));
    }
}
