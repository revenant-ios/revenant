#import "RevenantGK.h"
#import <math.h>

#pragma clang diagnostic ignored "-Wmismatched-parameter-types"

typedef NS_ENUM(NSInteger, RevenantGKBranchKind) {
    RevenantGKBranchValue = 0,
    RevenantGKBranchPredicate,
    RevenantGKBranchWeight
};

@interface RevenantGKDecisionBranch : NSObject <NSSecureCoding>
@property (nonatomic, readonly) RevenantGKBranchKind kind;
@property (nonatomic, readonly, strong) id object;
@property (nonatomic, readonly, strong) GKDecisionNode *child;
- (instancetype)initWithKind:(RevenantGKBranchKind)kind object:(id)object child:(GKDecisionNode *)child;
@end

@interface GKDecisionNode (RevenantGKDecision)
- (instancetype)initWithRevenantAttribute:(id)attribute;
- (id)revenant_attribute;
- (NSArray<RevenantGKDecisionBranch *> *)revenant_branches;
- (void)revenant_addBranch:(RevenantGKDecisionBranch *)branch;
@end

@implementation RevenantGKDecisionBranch

@synthesize kind = _kind, object = _object, child = _child;

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (instancetype)initWithKind:(RevenantGKBranchKind)kind object:(id)object child:(GKDecisionNode *)child
{
    self = [super init];
    if (self) {
        _kind = kind;
        _object = object;
        _child = child;
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeInteger:_kind forKey:@"RevenantGKKind"];
    [coder encodeObject:_object forKey:@"RevenantGKObject"];
    [coder encodeObject:_child forKey:@"RevenantGKChild"];
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    self = [super init];
    if (self) {
        _kind = (RevenantGKBranchKind)[coder decodeIntegerForKey:@"RevenantGKKind"];
        _object = [coder decodeObjectForKey:@"RevenantGKObject"];
        _child = [coder decodeObjectForKey:@"RevenantGKChild"];
    }
    return self;
}

@end

@implementation GKDecisionNode {
    id _attribute;
    NSMutableArray<RevenantGKDecisionBranch *> *_branches;
}

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (instancetype)initWithRevenantAttribute:(id)attribute
{
    self = [super init];
    if (self) {
        _attribute = attribute;
        _branches = [NSMutableArray array];
    }
    return self;
}

- (id)revenant_attribute
{
    return _attribute;
}

- (NSArray<RevenantGKDecisionBranch *> *)revenant_branches
{
    return [_branches copy];
}

- (void)revenant_addBranch:(RevenantGKDecisionBranch *)branch
{
    [_branches addObject:branch];
}

- (GKDecisionNode *)createBranchWithValue:(NSNumber *)value attribute:(id<NSObject>)attribute
{
    GKDecisionNode *child = [[GKDecisionNode alloc] initWithRevenantAttribute:attribute];
    [self revenant_addBranch:[[RevenantGKDecisionBranch alloc] initWithKind:RevenantGKBranchValue object:value child:child]];
    return child;
}

- (GKDecisionNode *)createBranchWithPredicate:(NSPredicate *)predicate attribute:(id<NSObject>)attribute
{
    GKDecisionNode *child = [[GKDecisionNode alloc] initWithRevenantAttribute:attribute];
    [self revenant_addBranch:[[RevenantGKDecisionBranch alloc] initWithKind:RevenantGKBranchPredicate object:predicate child:child]];
    return child;
}

- (GKDecisionNode *)createBranchWithWeight:(NSInteger)weight attribute:(id<NSObject>)attribute
{
    GKDecisionNode *child = [[GKDecisionNode alloc] initWithRevenantAttribute:attribute];
    [self revenant_addBranch:[[RevenantGKDecisionBranch alloc] initWithKind:RevenantGKBranchWeight object:@(weight) child:child]];
    return child;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeObject:_attribute forKey:@"RevenantGKAttribute"];
    [coder encodeObject:_branches forKey:@"RevenantGKBranches"];
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    self = [super init];
    if (self) {
        _attribute = [coder decodeObjectForKey:@"RevenantGKAttribute"];
        _branches = [NSMutableArray array];
        NSArray *branches = [coder decodeObjectForKey:@"RevenantGKBranches"];
        for (id branch in branches) {
            if (![branch isKindOfClass:[RevenantGKDecisionBranch class]]) {
                [NSException raise:NSInvalidArgumentException format:@"a decision branch is not a branch"];
            }
            [_branches addObject:branch];
        }
    }
    return self;
}

@end

static double RevenantGKEntropy(NSArray *actions)
{
    NSMutableDictionary<id, NSNumber *> *counts = [NSMutableDictionary dictionary];
    for (id action in actions) {
        counts[action] = @([counts[action] integerValue] + 1);
    }
    double total = (double)[actions count];
    double entropy = 0.0;
    for (NSNumber *count in [counts allValues]) {
        double p = [count doubleValue] / total;
        entropy -= p * log2(p);
    }
    return entropy;
}

static GKDecisionNode *RevenantGKLearn(NSArray<NSArray *> *examples, NSArray *actions, NSArray *attributes, NSArray<NSNumber *> *columns)
{
    NSMutableDictionary<id, NSNumber *> *actionCounts = [NSMutableDictionary dictionary];
    for (id action in actions) {
        actionCounts[action] = @([actionCounts[action] integerValue] + 1);
    }
    if ([actionCounts count] == 1 || [columns count] == 0) {
        id chosen = actions[0];
        NSInteger best = -1;
        for (id action in actions) {
            NSInteger count = [actionCounts[action] integerValue];
            if (count > best) {
                best = count;
                chosen = action;
            }
        }
        return [[GKDecisionNode alloc] initWithRevenantAttribute:chosen];
    }
    double base = RevenantGKEntropy(actions);
    NSUInteger bestColumn = 0;
    double bestGain = -INFINITY;
    for (NSUInteger index = 0; index < [columns count]; index++) {
        NSUInteger column = [columns[index] unsignedIntegerValue];
        NSMutableDictionary<id, NSMutableArray *> *groups = [NSMutableDictionary dictionary];
        NSMutableArray *order = [NSMutableArray array];
        for (NSUInteger row = 0; row < [examples count]; row++) {
            id value = examples[row][column];
            if (!groups[value]) {
                groups[value] = [NSMutableArray array];
                [order addObject:value];
            }
            [groups[value] addObject:actions[row]];
        }
        double remaining = 0.0;
        for (id value in order) {
            remaining += ((double)[groups[value] count] / (double)[actions count]) * RevenantGKEntropy(groups[value]);
        }
        double gain = base - remaining;
        if (gain > bestGain) {
            bestGain = gain;
            bestColumn = index;
        }
    }
    NSUInteger column = [columns[bestColumn] unsignedIntegerValue];
    GKDecisionNode *node = [[GKDecisionNode alloc] initWithRevenantAttribute:attributes[column]];
    NSMutableArray *values = [NSMutableArray array];
    for (NSArray *example in examples) {
        if (![values containsObject:example[column]]) {
            [values addObject:example[column]];
        }
    }
    NSMutableArray<NSNumber *> *rest = [NSMutableArray array];
    for (NSUInteger index = 0; index < [columns count]; index++) {
        if (index != bestColumn) {
            [rest addObject:columns[index]];
        }
    }
    for (id value in values) {
        NSMutableArray *subExamples = [NSMutableArray array];
        NSMutableArray *subActions = [NSMutableArray array];
        for (NSUInteger row = 0; row < [examples count]; row++) {
            if ([examples[row][column] isEqual:value]) {
                [subExamples addObject:examples[row]];
                [subActions addObject:actions[row]];
            }
        }
        GKDecisionNode *child = RevenantGKLearn(subExamples, subActions, attributes, rest);
        [node revenant_addBranch:[[RevenantGKDecisionBranch alloc] initWithKind:RevenantGKBranchValue object:value child:child]];
    }
    return node;
}

@implementation GKDecisionTree {
    GKDecisionNode *_root;
    GKRandomSource *_randomSource;
}

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (instancetype)initWithAttribute:(id<NSObject>)attribute
{
    self = [super init];
    if (self) {
        _root = [[GKDecisionNode alloc] initWithRevenantAttribute:attribute];
    }
    return self;
}

- (instancetype)initWithExamples:(NSArray<NSArray<id<NSObject>> *> *)examples
                         actions:(NSArray<id<NSObject>> *)actions
                      attributes:(NSArray<id<NSObject>> *)attributes
{
    self = [super init];
    if (self) {
        BOOL consistent = [examples count] == [actions count];
        for (NSArray *example in examples) {
            if ([example count] != [attributes count]) {
                consistent = NO;
            }
        }
        if (!consistent) {
            NSLog(@"GKDecisionTree: the examples, actions and attributes do not agree in number; the tree learns nothing");
            _root = [[GKDecisionNode alloc] initWithRevenantAttribute:nil];
        } else if ([examples count] == 0) {
            _root = [[GKDecisionNode alloc] initWithRevenantAttribute:nil];
        } else {
            NSMutableArray<NSNumber *> *columns = [NSMutableArray array];
            for (NSUInteger index = 0; index < [attributes count]; index++) {
                [columns addObject:@(index)];
            }
            _root = RevenantGKLearn(examples, actions, attributes, columns);
        }
    }
    return self;
}

- (GKDecisionNode *)rootNode
{
    return _root;
}

- (GKRandomSource *)randomSource
{
    return _randomSource ?: [GKRandomSource sharedRandom];
}

- (void)setRandomSource:(GKRandomSource *)randomSource
{
    _randomSource = [randomSource copy];
}

- (id<NSObject>)findActionForAnswers:(NSDictionary<id<NSObject>, id<NSObject>> *)answers
{
    GKDecisionNode *node = _root;
    BOOL atRoot = YES;
    while (node) {
        NSArray<RevenantGKDecisionBranch *> *branches = [node revenant_branches];
        if ([branches count] == 0) {
            return atRoot ? nil : [node revenant_attribute];
        }
        atRoot = NO;
        id answer = answers[[node revenant_attribute]];
        RevenantGKDecisionBranch *chosen = nil;
        NSInteger totalWeight = 0;
        for (RevenantGKDecisionBranch *branch in branches) {
            if (branch.kind == RevenantGKBranchWeight) {
                totalWeight += [branch.object integerValue];
            }
        }
        if (totalWeight > 0) {
            NSUInteger draw = [[self randomSource] nextIntWithUpperBound:(NSUInteger)totalWeight];
            NSUInteger running = 0;
            for (RevenantGKDecisionBranch *branch in branches) {
                if (branch.kind != RevenantGKBranchWeight) {
                    continue;
                }
                running += (NSUInteger)[branch.object integerValue];
                if (draw < running) {
                    chosen = branch;
                    break;
                }
            }
        } else {
            for (RevenantGKDecisionBranch *branch in branches) {
                if (branch.kind == RevenantGKBranchValue && answer && [branch.object isEqual:answer]) {
                    chosen = branch;
                    break;
                }
                if (branch.kind == RevenantGKBranchPredicate && answer && [branch.object evaluateWithObject:answer]) {
                    chosen = branch;
                    break;
                }
            }
        }
        if (!chosen) {
            return nil;
        }
        node = chosen.child;
    }
    return nil;
}

- (BOOL)exportToURL:(NSURL *)url error:(NSError * __autoreleasing * _Nullable)error
{
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:self];
    NSError *writeError = nil;
    BOOL written = [data writeToURL:url options:NSDataWritingAtomic error:&writeError];
    if (!written && error) {
        *error = writeError;
    }
    return written;
}

- (instancetype)initWithURL:(NSURL *)url error:(NSError * __autoreleasing * _Nullable)error
{
    NSError *readError = nil;
    NSData *data = [NSData dataWithContentsOfURL:url options:0 error:&readError];
    if (!data) {
        if (error) {
            *error = readError;
        }
        return nil;
    }
    id tree = nil;
    @try {
        tree = [NSKeyedUnarchiver unarchiveObjectWithData:data];
    }
    @catch (NSException *exception) {
        if (error) {
            *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSPropertyListReadCorruptError userInfo:@{NSLocalizedDescriptionKey: exception.reason ?: exception.name}];
        }
        return nil;
    }
    if (![tree isKindOfClass:[GKDecisionTree class]]) {
        if (error) {
            *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSPropertyListReadCorruptError userInfo:nil];
        }
        return nil;
    }
    return tree;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeObject:_root forKey:@"RevenantGKRoot"];
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    self = [super init];
    if (self) {
        id root = [coder decodeObjectForKey:@"RevenantGKRoot"];
        if (root && ![root isKindOfClass:[GKDecisionNode class]]) {
            [NSException raise:NSInvalidArgumentException format:@"the decision tree root is not a node"];
        }
        _root = root;
    }
    return self;
}

@end
