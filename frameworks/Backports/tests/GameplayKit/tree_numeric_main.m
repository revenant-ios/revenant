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

static void learned(const char *label, NSArray *examples, NSArray *actions)
{
    GKDecisionTree *tree = [[GKDecisionTree alloc] initWithExamples:examples actions:actions attributes:@[@"distance", @"pad"]];
    NSUInteger right = 0;
    for (NSUInteger index = 0; index < [examples count]; index++) {
        id found = [tree findActionForAnswers:@{@"distance": examples[index][0], @"pad": @0}];
        right += [found isEqual:actions[index]] ? 1 : 0;
    }
    NSUInteger known = 0, asked = 0;
    for (double x = -5.0; x <= 100.0 + 1e-9; x += 0.25) {
        id found = [tree findActionForAnswers:@{@"distance": @(x), @"pad": @0}];
        known += found && [actions containsObject:found] ? 1 : 0;
        asked++;
    }
    printf("%s: %lu of %lu examples answered with their action, %lu of %lu other values with a learned action\n", label,
           (unsigned long)right, (unsigned long)[examples count], (unsigned long)known, (unsigned long)asked);
}

static void answer(const char *label, GKDecisionTree *tree, id value)
{
    id found = [tree findActionForAnswers:@{@"distance": value ?: [NSNull null], @"pad": @0}];
    printf("%s -> %s\n", label, found ? [[found description] UTF8String] : "nil");
}

int main(void)
{
    @autoreleasepool {
        learned("L1 5 20 80", @[@[@5, @0], @[@20, @0], @[@80, @0]], @[@"roll", @"jump", @"fly"]);
        learned("L2 20 5 80", @[@[@20, @0], @[@5, @0], @[@80, @0]], @[@"jump", @"roll", @"fly"]);
        learned("L3 5 20 50 80", @[@[@5, @0], @[@20, @0], @[@50, @0], @[@80, @0]], @[@"roll", @"jump", @"walk", @"fly"]);
        learned("L4 5 10 15 20", @[@[@5, @0], @[@10, @0], @[@15, @0], @[@20, @0]], @[@"a", @"b", @"b", @"c"]);
        learned("L5 10 20 30 40 ABAB", @[@[@10, @0], @[@20, @0], @[@30, @0], @[@40, @0]], @[@"A", @"B", @"A", @"B"]);
        learned("L6 10 20 30 40 ABBA", @[@[@10, @0], @[@20, @0], @[@30, @0], @[@40, @0]], @[@"A", @"B", @"B", @"A"]);
        learned("L7 10 30 AB", @[@[@10, @0], @[@30, @0]], @[@"A", @"B"]);
        sweep("L8 10 20 30 40 AABB", @[@[@10, @0], @[@20, @0], @[@30, @0], @[@40, @0]], @[@"A", @"A", @"B", @"B"]);
        sweep("L9 10 20 30 40 BAAA", @[@[@10, @0], @[@20, @0], @[@30, @0], @[@40, @0]], @[@"B", @"A", @"A", @"A"]);
        learned("L10 10 30 60 ABA", @[@[@10, @0], @[@30, @0], @[@60, @0]], @[@"A", @"B", @"A"]);

        GKDecisionTree *tree = [[GKDecisionTree alloc] initWithExamples:@[@[@5, @0], @[@20, @0], @[@80, @0]] actions:@[@"roll", @"jump", @"fly"] attributes:@[@"distance", @"pad"]];
        answer("L1 answer far", tree, @"far");
        answer("L1 answer null", tree, [NSNull null]);
        answer("L1 answer nil", tree, nil);
        answer("L1 answer date", tree, [NSDate dateWithTimeIntervalSince1970:0]);

        NSObject *plainA = [[NSObject alloc] init];
        NSObject *plainB = [[NSObject alloc] init];
        GKDecisionTree *plain = [[GKDecisionTree alloc] initWithExamples:@[@[@10, @0], @[@20, @0], @[@30, @0], @[@40, @0]] actions:@[plainA, plainB, plainA, plainB] attributes:@[@"distance", @"pad"]];
        printf("plain action at 10 is first %d, at 20 is second %d\n", [plain findActionForAnswers:@{@"distance": @10, @"pad": @0}] == plainA, [plain findActionForAnswers:@{@"distance": @20, @"pad": @0}] == plainB);
        NSData *archive = [NSKeyedArchiver archivedDataWithRootObject:tree];
        GKDecisionTree *back = [NSKeyedUnarchiver unarchiveObjectWithData:archive];
        NSUInteger same = 0, asked = 0;
        for (double x = -5.0; x <= 100.0 + 1e-9; x += 0.25) {
            NSDictionary *answers = @{@"distance": @(x), @"pad": @0};
            same += [[back findActionForAnswers:answers] isEqual:[tree findActionForAnswers:answers]] ? 1 : 0;
            asked++;
        }
        printf("round trip class %s gives the same answer for %lu of %lu values\n", class_name(back).UTF8String, (unsigned long)same, (unsigned long)asked);
        printf("supports secure coding %d\n", [GKDecisionTree supportsSecureCoding]);

        learned("colours", @[@[@"red", @0], @[@"blue", @0], @[@"green", @0]], @[@"a", @"b", @"c"]);
    }
    return 0;
}
