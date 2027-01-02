#import <Foundation/Foundation.h>
#import <GameplayKit/GameplayKit.h>

static const char *text(id object)
{
    return object ? [[object description] UTF8String] : "nil";
}

static void raise_check(const char *label, void (^body)(void))
{
    @try {
        body();
        printf("%s: no exception\n", label);
    } @catch (NSException *exception) {
        printf("%s: raised %s\n", label, exception.name.UTF8String);
    }
}

int main(void)
{
    @autoreleasepool {
        NSArray *examples = @[@[@20, @8], @[@15, @14], @[@30, @2], @[@5, @20]];
        NSArray *actions = @[@"jump", @"roll", @"jump", @"roll"];
        NSArray *attributes = @[@"distance", @"height"];
        GKDecisionTree *tree = [[GKDecisionTree alloc] initWithExamples:examples actions:actions attributes:attributes];
        printf("learned root is node %d\n", tree.rootNode != nil);
        for (NSUInteger row = 0; row < [examples count]; row++) {
            NSDictionary *answers = @{@"distance": examples[row][0], @"height": examples[row][1]};
            printf("example %lu -> %s (expected %s)\n", (unsigned long)row, text([tree findActionForAnswers:answers]), text(actions[row]));
        }
        raise_check("example and action counts differ", ^{
            (void)[[GKDecisionTree alloc] initWithExamples:@[@[@1]] actions:@[] attributes:@[@"x"]];
        });
        raise_check("answer and attribute counts differ", ^{
            (void)[[GKDecisionTree alloc] initWithExamples:@[@[@1, @2]] actions:@[@"a"] attributes:@[@"x"]];
        });

        GKDecisionTree *single = [[GKDecisionTree alloc] initWithAttribute:@"root"];
        printf("single root node %d\n", single.rootNode != nil);
        printf("single answer for root=1 %s\n", text([single findActionForAnswers:@{@"root": @1}]));
        GKDecisionNode *valueNode = [single.rootNode createBranchWithValue:@1 attribute:@"one"];
        printf("value branch node %d\n", valueNode != nil);
        printf("value 1 -> %s\n", text([single findActionForAnswers:@{@"root": @1}]));
        printf("value 2 -> %s\n", text([single findActionForAnswers:@{@"root": @2}]));

        GKDecisionTree *predicates = [[GKDecisionTree alloc] initWithAttribute:@"x"];
        [predicates.rootNode createBranchWithPredicate:[NSPredicate predicateWithFormat:@"SELF > 3"] attribute:@"big"];
        [predicates.rootNode createBranchWithPredicate:[NSPredicate predicateWithFormat:@"SELF <= 3"] attribute:@"small"];
        printf("predicate 5 -> %s\n", text([predicates findActionForAnswers:@{@"x": @5}]));
        printf("predicate 1 -> %s\n", text([predicates findActionForAnswers:@{@"x": @1}]));
        printf("predicate 3 -> %s\n", text([predicates findActionForAnswers:@{@"x": @3}]));

        GKDecisionTree *weighted = [[GKDecisionTree alloc] initWithAttribute:@"x"];
        [weighted.rootNode createBranchWithWeight:1 attribute:@"only"];
        [weighted.rootNode createBranchWithWeight:0 attribute:@"never"];
        BOOL neverPicked = YES;
        for (int run = 0; run < 200; run++) {
            if ([[weighted findActionForAnswers:@{@"x": @1}] isEqual:@"never"]) {
                neverPicked = NO;
            }
        }
        printf("zero weight never chosen %d\n", neverPicked);
        printf("weight 1 branch chosen %s\n", text([weighted findActionForAnswers:@{@"x": @1}]));

        GKDecisionTree *withSource = [[GKDecisionTree alloc] initWithAttribute:@"x"];
        withSource.randomSource = [GKRandomSource sharedRandom];
        printf("random source set %d\n", withSource.randomSource != nil);
    }
    return 0;
}
