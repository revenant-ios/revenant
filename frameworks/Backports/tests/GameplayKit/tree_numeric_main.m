#import <Foundation/Foundation.h>
#import <GameplayKit/GameplayKit.h>

static NSString *class_name(id object)
{
    NSString *name = NSStringFromClass([object class]);
#if defined(REVENANT_HOST_BUILD)
    if ([name hasPrefix:@"Revenant"]) {
        name = [name substringFromIndex:strlen("Revenant")];
    }
#endif
    return name;
}

static void sweep(const char *label, NSArray *examples, NSArray *actions)
{
    GKDecisionTree *tree = [[GKDecisionTree alloc] initWithExamples:examples actions:actions attributes:@[@"distance", @"pad"]];
    printf("%s:", label);
    NSString *previous = nil;
    double start = -5.0;
    for (double x = -5.0; x <= 100.0 + 1e-9; x += 0.25) {
        id found = [tree findActionForAnswers:@{@"distance": @(x), @"pad": @0}];
        NSString *action = found ? [found description] : @"nil";
        if (![action isEqualToString:previous]) {
            if (previous) {
                printf(" [%g..%g]%s", start, x - 0.25, previous.UTF8String);
            }
            previous = action;
            start = x;
        }
    }
    printf(" [%g..100]%s\n", start, previous.UTF8String);
}

static void answer(const char *label, GKDecisionTree *tree, id value)
{
    id found = [tree findActionForAnswers:@{@"distance": value ?: [NSNull null], @"pad": @0}];
    printf("%s -> %s\n", label, found ? [[found description] UTF8String] : "nil");
}

int main(void)
{
    @autoreleasepool {
        sweep("L1 5 20 80", @[@[@5, @0], @[@20, @0], @[@80, @0]], @[@"roll", @"jump", @"fly"]);
        sweep("L2 20 5 80", @[@[@20, @0], @[@5, @0], @[@80, @0]], @[@"jump", @"roll", @"fly"]);
        sweep("L3 5 20 50 80", @[@[@5, @0], @[@20, @0], @[@50, @0], @[@80, @0]], @[@"roll", @"jump", @"walk", @"fly"]);
        sweep("L4 5 10 15 20", @[@[@5, @0], @[@10, @0], @[@15, @0], @[@20, @0]], @[@"a", @"b", @"b", @"c"]);
        sweep("L5 10 20 30 40 ABAB", @[@[@10, @0], @[@20, @0], @[@30, @0], @[@40, @0]], @[@"A", @"B", @"A", @"B"]);
        sweep("L6 10 20 30 40 ABBA", @[@[@10, @0], @[@20, @0], @[@30, @0], @[@40, @0]], @[@"A", @"B", @"B", @"A"]);
        sweep("L7 10 30 AB", @[@[@10, @0], @[@30, @0]], @[@"A", @"B"]);
        sweep("L8 10 20 30 40 AABB", @[@[@10, @0], @[@20, @0], @[@30, @0], @[@40, @0]], @[@"A", @"A", @"B", @"B"]);
        sweep("L9 10 20 30 40 BAAA", @[@[@10, @0], @[@20, @0], @[@30, @0], @[@40, @0]], @[@"B", @"A", @"A", @"A"]);
        sweep("L10 10 30 60 ABA", @[@[@10, @0], @[@30, @0], @[@60, @0]], @[@"A", @"B", @"A"]);

        GKDecisionTree *tree = [[GKDecisionTree alloc] initWithExamples:@[@[@5, @0], @[@20, @0], @[@80, @0]] actions:@[@"roll", @"jump", @"fly"] attributes:@[@"distance", @"pad"]];
        answer("L1 answer 37", tree, @37);
        answer("L1 answer far", tree, @"far");
        answer("L1 answer null", tree, [NSNull null]);
        answer("L1 answer nil", tree, nil);
        answer("L1 answer date", tree, [NSDate dateWithTimeIntervalSince1970:0]);

        NSObject *plainA = [[NSObject alloc] init];
        NSObject *plainB = [[NSObject alloc] init];
        GKDecisionTree *plain = [[GKDecisionTree alloc] initWithExamples:@[@[@10, @0], @[@20, @0], @[@30, @0], @[@40, @0]] actions:@[plainA, plainB, plainA, plainB] attributes:@[@"distance", @"pad"]];
        printf("plain action at 15 is first %d, at 25 is second %d\n", [plain findActionForAnswers:@{@"distance": @15, @"pad": @0}] == plainA, [plain findActionForAnswers:@{@"distance": @25, @"pad": @0}] == plainB);
        NSData *archive = [NSKeyedArchiver archivedDataWithRootObject:tree];
        GKDecisionTree *back = [NSKeyedUnarchiver unarchiveObjectWithData:archive];
        printf("round trip class %s answers 37 %s 5 %s\n", class_name(back).UTF8String,
               [[[back findActionForAnswers:@{@"distance": @37, @"pad": @0}] description] UTF8String],
               [[[back findActionForAnswers:@{@"distance": @5, @"pad": @0}] description] UTF8String]);
        printf("supports secure coding %d\n", [GKDecisionTree supportsSecureCoding]);

        GKDecisionTree *colours = [[GKDecisionTree alloc] initWithExamples:@[@[@"red", @0], @[@"blue", @0], @[@"green", @0]] actions:@[@"a", @"b", @"c"] attributes:@[@"distance", @"pad"]];
        answer("colour red", colours, @"red");
        answer("colour pink", colours, @"pink");
        answer("colour empty", colours, @"");
        answer("colour nil", colours, nil);
        answer("colour null", colours, [NSNull null]);
    }
    return 0;
}
