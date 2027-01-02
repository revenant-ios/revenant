#import "RevenantGK.h"
#import <math.h>

#pragma clang diagnostic ignored "-Wmismatched-parameter-types"

typedef NS_ENUM(NSInteger, RevenantGKBranchKind) {
    RevenantGKBranchValue = 0,
    RevenantGKBranchPredicate,
    RevenantGKBranchWeight,
    RevenantGKBranchAtMost,
    RevenantGKBranchAbove,
    RevenantGKBranchOther
};

static NSSet *RevenantGKCodedClasses(void)
{
    return [NSSet setWithObjects:[NSString class], [NSNumber class], [NSData class], [NSDate class], [NSNull class],
            [NSArray class], [NSDictionary class], [NSSet class], [NSURL class], [NSPredicate class], nil];
}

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
        _object = [coder decodeObjectOfClasses:RevenantGKCodedClasses() forKey:@"RevenantGKObject"];
        _child = [coder decodeObjectOfClass:[GKDecisionNode class] forKey:@"RevenantGKChild"];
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
        _attribute = [coder decodeObjectOfClasses:RevenantGKCodedClasses() forKey:@"RevenantGKAttribute"];
        _branches = [NSMutableArray array];
        NSArray *branches = [coder decodeObjectOfClasses:[NSSet setWithObjects:[NSArray class], [RevenantGKDecisionBranch class], nil] forKey:@"RevenantGKBranches"];
        for (id branch in branches) {
            [_branches addObject:branch];
        }
    }
    return self;
}

@end

typedef struct {
    NSArray *rows;
    NSArray *actions;
    NSArray *attributes;
    NSInteger *classOf;
    NSInteger classCount;
    NSArray *classRepresentative;
} RevenantGKLearning;

typedef NS_ENUM(NSInteger, RevenantGKSplitKind) {
    RevenantGKSplitEqual = 0,
    RevenantGKSplitAtMost
};

typedef struct {
    NSUInteger column;
    RevenantGKSplitKind kind;
    __unsafe_unretained id value;
    double threshold;
    double gain;
} RevenantGKSplit;

static double RevenantGKEntropy(const NSInteger *counts, NSInteger classes, NSInteger total)
{
    if (total == 0) {
        return 0.0;
    }
    double entropy = 0.0;
    for (NSInteger index = 0; index < classes; index++) {
        if (counts[index] > 0) {
            double p = (double)counts[index] / (double)total;
            entropy -= p * log2(p);
        }
    }
    return entropy;
}

static id RevenantGKValue(RevenantGKLearning *learning, NSNumber *row, NSUInteger column)
{
    return ((NSArray *)learning->rows[[row integerValue]])[column];
}

static double RevenantGKSplitGain(RevenantGKLearning *learning, NSArray *subset, RevenantGKSplit *split)
{
    NSInteger classes = learning->classCount;
    NSInteger *all = calloc((size_t)classes, sizeof(NSInteger));
    NSInteger *left = calloc((size_t)classes, sizeof(NSInteger));
    NSInteger *right = calloc((size_t)classes, sizeof(NSInteger));
    NSInteger leftCount = 0, rightCount = 0;
    for (NSNumber *row in subset) {
        NSInteger cls = learning->classOf[[row integerValue]];
        all[cls]++;
        id value = RevenantGKValue(learning, row, split->column);
        BOOL toLeft;
        if (split->kind == RevenantGKSplitEqual) {
            toLeft = [value isEqual:split->value];
        } else {
            toLeft = [value isKindOfClass:[NSNumber class]] && [(NSNumber *)value doubleValue] <= split->threshold;
        }
        if (toLeft) {
            left[cls]++;
            leftCount++;
        } else {
            right[cls]++;
            rightCount++;
        }
    }
    NSInteger count = (NSInteger)[subset count];
    double remaining = ((double)leftCount / (double)count) * RevenantGKEntropy(left, classes, leftCount)
        + ((double)rightCount / (double)count) * RevenantGKEntropy(right, classes, rightCount);
    double gain = RevenantGKEntropy(all, classes, count) - remaining;
    free(all);
    free(left);
    free(right);
    return gain;
}

static GKDecisionNode *RevenantGKLearn(RevenantGKLearning *learning, NSArray *subset, NSArray *columns)
{
    NSInteger classes = learning->classCount;
    NSInteger *counts = calloc((size_t)classes, sizeof(NSInteger));
    for (NSNumber *row in subset) {
        counts[learning->classOf[[row integerValue]]]++;
    }
    NSInteger present = 0, majority = 0;
    for (NSInteger index = 0; index < classes; index++) {
        if (counts[index] > 0) {
            present++;
        }
        if (counts[index] > counts[majority]) {
            majority = index;
        }
    }
    free(counts);
    if (present <= 1 || [columns count] == 0) {
        return [[GKDecisionNode alloc] initWithRevenantAttribute:learning->classRepresentative[majority]];
    }

    NSMutableArray *candidates = [NSMutableArray array];
    double best = 1e-12;
    for (NSNumber *candidate in columns) {
        NSUInteger column = [candidate unsignedIntegerValue];
        NSMutableArray *distinct = [NSMutableArray array];
        BOOL numeric = YES;
        for (NSNumber *row in subset) {
            id value = RevenantGKValue(learning, row, column);
            if (![value isKindOfClass:[NSNumber class]]) {
                numeric = NO;
            }
            BOOL seen = NO;
            for (id known in distinct) {
                if ([known isEqual:value]) {
                    seen = YES;
                    break;
                }
            }
            if (!seen) {
                [distinct addObject:value];
            }
        }
        if ([distinct count] < 2) {
            continue;
        }
        for (id value in distinct) {
            RevenantGKSplit split = {column, RevenantGKSplitEqual, value, 0.0, 0.0};
            split.gain = RevenantGKSplitGain(learning, subset, &split);
            if (split.gain > best + 1e-12) {
                best = split.gain;
                [candidates removeAllObjects];
            }
            if (split.gain >= best - 1e-12) {
                [candidates addObject:[NSValue valueWithBytes:&split objCType:@encode(RevenantGKSplit)]];
            }
        }
        if (numeric) {
            NSArray *sorted = [distinct sortedArrayUsingSelector:@selector(compare:)];
            for (NSUInteger index = 0; index + 1 < [sorted count]; index++) {
                double cut = ([sorted[index] doubleValue] + [sorted[index + 1] doubleValue]) / 2.0;
                RevenantGKSplit split = {column, RevenantGKSplitAtMost, nil, cut, 0.0};
                split.gain = RevenantGKSplitGain(learning, subset, &split);
                if (split.gain > best + 1e-12) {
                    best = split.gain;
                    [candidates removeAllObjects];
                }
                if (split.gain >= best - 1e-12) {
                    [candidates addObject:[NSValue valueWithBytes:&split objCType:@encode(RevenantGKSplit)]];
                }
            }
        }
    }
    if ([candidates count] == 0) {
        return [[GKDecisionNode alloc] initWithRevenantAttribute:learning->classRepresentative[majority]];
    }
    NSUInteger pick = [candidates count] == 1 ? 0 : [[GKRandomSource sharedRandom] nextIntWithUpperBound:[candidates count]];
    RevenantGKSplit chosen;
    [candidates[pick] getValue:&chosen];

    GKDecisionNode *node = [[GKDecisionNode alloc] initWithRevenantAttribute:learning->attributes[chosen.column]];
    NSMutableArray *inside = [NSMutableArray array];
    NSMutableArray *outside = [NSMutableArray array];
    for (NSNumber *row in subset) {
        id value = RevenantGKValue(learning, row, chosen.column);
        BOOL toInside;
        if (chosen.kind == RevenantGKSplitEqual) {
            toInside = [value isEqual:chosen.value];
        } else {
            toInside = [value isKindOfClass:[NSNumber class]] && [(NSNumber *)value doubleValue] <= chosen.threshold;
        }
        [toInside ? inside : outside addObject:row];
    }
    GKDecisionNode *insideChild = RevenantGKLearn(learning, inside, columns);
    GKDecisionNode *outsideChild = RevenantGKLearn(learning, outside, columns);
    if (chosen.kind == RevenantGKSplitEqual) {
        [node revenant_addBranch:[[RevenantGKDecisionBranch alloc] initWithKind:RevenantGKBranchValue object:chosen.value child:insideChild]];
        [node revenant_addBranch:[[RevenantGKDecisionBranch alloc] initWithKind:RevenantGKBranchOther object:nil child:outsideChild]];
    } else {
        [node revenant_addBranch:[[RevenantGKDecisionBranch alloc] initWithKind:RevenantGKBranchAtMost object:@(chosen.threshold) child:insideChild]];
        [node revenant_addBranch:[[RevenantGKDecisionBranch alloc] initWithKind:RevenantGKBranchAbove object:@(chosen.threshold) child:outsideChild]];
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
            NSMutableArray *classRepresentative = [NSMutableArray array];
            NSMutableArray *classOfList = [NSMutableArray array];
            for (id action in actions) {
                NSInteger found = -1;
                for (NSUInteger index = 0; index < [classRepresentative count]; index++) {
                    if ([classRepresentative[index] isEqual:action]) {
                        found = (NSInteger)index;
                        break;
                    }
                }
                if (found < 0) {
                    found = (NSInteger)[classRepresentative count];
                    [classRepresentative addObject:action];
                }
                [classOfList addObject:@(found)];
            }
            NSInteger *classOf = calloc([actions count], sizeof(NSInteger));
            for (NSUInteger index = 0; index < [classOfList count]; index++) {
                classOf[index] = [classOfList[index] integerValue];
            }
            RevenantGKLearning learning = {examples, actions, attributes, classOf, (NSInteger)[classRepresentative count], classRepresentative};
            NSMutableArray *rows = [NSMutableArray array];
            for (NSUInteger index = 0; index < [examples count]; index++) {
                [rows addObject:@(index)];
            }
            NSMutableArray *columns = [NSMutableArray array];
            for (NSUInteger index = 0; index < [attributes count]; index++) {
                [columns addObject:@(index)];
            }
            _root = RevenantGKLearn(&learning, rows, columns);
            free(classOf);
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
        BOOL numeric = NO;
        for (RevenantGKDecisionBranch *branch in branches) {
            if (branch.kind == RevenantGKBranchAtMost || branch.kind == RevenantGKBranchAbove) {
                numeric = YES;
                break;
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
        } else if (numeric) {
            BOOL number = [answer isKindOfClass:[NSNumber class]];
            double x = number ? [(NSNumber *)answer doubleValue] : -INFINITY;
            for (RevenantGKDecisionBranch *branch in branches) {
                double cut = [branch.object doubleValue];
                if ((branch.kind == RevenantGKBranchAtMost && x <= cut) || (branch.kind == RevenantGKBranchAbove && x > cut)) {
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
            if (!chosen) {
                for (RevenantGKDecisionBranch *branch in branches) {
                    if (branch.kind == RevenantGKBranchOther) {
                        chosen = branch;
                        break;
                    }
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
        _root = [coder decodeObjectOfClass:[GKDecisionNode class] forKey:@"RevenantGKRoot"];
    }
    return self;
}

@end
