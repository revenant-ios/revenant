#if defined(REVENANT_HOST_BUILD)
#define SKRange RevenantSKRange
#define SKConstraint RevenantSKConstraint
#define SKReachConstraints RevenantSKReachConstraints
#define SKRegion RevenantSKRegion
#endif

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <SpriteKit/SpriteKit.h>

static NSString *class_name(Class cls)
{
    NSString *name = NSStringFromClass(cls);
#if defined(REVENANT_HOST_BUILD)
    if ([name hasPrefix:@"Revenant"]) {
        name = [name substringFromIndex:strlen("Revenant")];
    }
#endif
    return name;
}

static void report_raise(NSString *label, void (^body)(void))
{
    @try {
        body();
        printf("%s: no exception\n", label.UTF8String);
    } @catch (NSException *exception) {
        printf("%s: raised %s\n", label.UTF8String, exception.name.UTF8String);
    }
}

static const char *describe_float(CGFloat value)
{
    static char buffers[8][64];
    static int next = 0;
    char *buffer = buffers[next];
    next = (next + 1) % 8;
    if (isnan(value)) {
        snprintf(buffer, 64, "nan");
    } else if (isinf(value)) {
        snprintf(buffer, 64, value > 0 ? "+inf" : "-inf");
    } else {
        snprintf(buffer, 64, "%.17g", (double)value);
    }
    return buffer;
}

static void print_range(NSString *label, SKRange *range)
{
    printf("%s class: %s\n", label.UTF8String, class_name([range class]).UTF8String);
    printf("%s lowerLimit: %s\n", label.UTF8String, describe_float(range.lowerLimit));
    printf("%s upperLimit: %s\n", label.UTF8String, describe_float(range.upperLimit));
}

static void print_region_points(NSString *label, SKRegion *region)
{
    CGPoint points[] = {
        {0, 0}, {5, 0}, {9.5, 0}, {10, 0}, {10.5, 0}, {0, 10}, {-9.5, 3}, {7, 7}, {100, -100}, {-3, -4}, {20, 20},
        {-10, 0}, {0, 5}, {0, -5}, {-5, -5}, {-4, -2}, {4, 2}, {4.5, 0}, {0, -10}, {-2, 0}
    };
    NSMutableString *line = [NSMutableString string];
    for (size_t index = 0; index < sizeof(points) / sizeof(points[0]); index++) {
        [line appendFormat:@"%d", [region containsPoint:points[index]]];
    }
    printf("%s contains: %s\n", label.UTF8String, line.UTF8String);
}

static id round_trip(id object, NSArray *classes)
{
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:object];
    return [NSKeyedUnarchiver unarchivedObjectOfClasses:[NSSet setWithArray:classes] fromData:data error:NULL];
}

static CGPathRef rectangle_path(CGFloat x, CGFloat y, CGFloat width, CGFloat height)
{
    CGMutablePathRef path = CGPathCreateMutable();
    CGPathAddRect(path, NULL, CGRectMake(x, y, width, height));
    return path;
}

int main(void)
{
    @autoreleasepool {
        SKRange *plain = [[SKRange alloc] init];
        print_range(@"plain", plain);
        printf("plain supportsSecureCoding: %d\n", [SKRange supportsSecureCoding]);

        SKRange *bounded = [SKRange rangeWithLowerLimit:2 upperLimit:8];
        print_range(@"bounded", bounded);
        print_range(@"lower only", [SKRange rangeWithLowerLimit:3]);
        print_range(@"upper only", [SKRange rangeWithUpperLimit:9]);
        print_range(@"constant", [SKRange rangeWithConstantValue:4]);
        print_range(@"value variance", [SKRange rangeWithValue:10 variance:1.5]);
        print_range(@"no limits", [SKRange rangeWithNoLimits]);
        print_range(@"init range", [[SKRange alloc] initWithLowerLimit:-1 upperLimit:1]);
        printf("bounded class is SKRange: %d\n", [bounded isKindOfClass:[SKRange class]]);

        SKRange *edited = [SKRange rangeWithLowerLimit:0 upperLimit:1];
        edited.lowerLimit = 5;
        edited.upperLimit = 6;
        print_range(@"edited", edited);
        SKRange *editedCopy = [edited copy];
        printf("copy class: %s\n", class_name([editedCopy class]).UTF8String);
        printf("copy is a new object: %d\n", editedCopy != edited);
        print_range(@"copy", editedCopy);
        editedCopy.upperLimit = 99;
        print_range(@"copy edited", editedCopy);
        print_range(@"edited after copy edit", edited);
        printf("copy isEqual original: %d\n", [editedCopy isEqual:edited]);
        printf("identical isEqual: %d\n", [edited isEqual:[SKRange rangeWithLowerLimit:5 upperLimit:6]]);
        printf("range isEqual other value: %d\n", [edited isEqual:[SKRange rangeWithLowerLimit:5 upperLimit:7]]);
        SKRange *decoded = round_trip(edited, @[[SKRange class]]);
        printf("decoded class: %s\n", decoded ? class_name([decoded class]).UTF8String : "nil");
        if (decoded) {
            print_range(@"decoded", decoded);
        }
        SKRange *decodedInfinite = round_trip([SKRange rangeWithNoLimits], @[[SKRange class]]);
        if (decodedInfinite) {
            print_range(@"decoded infinite", decodedInfinite);
        }

        SKRegion *infinite = [SKRegion infiniteRegion];
        printf("infinite class: %s\n", class_name([infinite class]).UTF8String);
        printf("infinite path: %s\n", infinite.path ? "set" : "nil");
        print_region_points(@"infinite", infinite);
        SKRegion *empty = [infinite inverseRegion];
        print_region_points(@"inverse of infinite", empty);
        SKRegion *disc = [[SKRegion alloc] initWithRadius:10];
        printf("radius class: %s\n", class_name([disc class]).UTF8String);
        print_region_points(@"radius", disc);
        print_region_points(@"inverse of radius", [disc inverseRegion]);
        SKRegion *sized = [[SKRegion alloc] initWithSize:CGSizeMake(20, 10)];
        print_region_points(@"size", sized);
        CGPathRef rect = rectangle_path(-4, -2, 8, 4);
        SKRegion *pathRegion = [[SKRegion alloc] initWithPath:rect];
        print_region_points(@"path", pathRegion);
        printf("path property same pointer: %d\n", pathRegion.path == rect);
        CGPathRelease(rect);
        SKRegion *joined = [disc regionByUnionWithRegion:pathRegion];
        print_region_points(@"union", joined);
        SKRegion *difference = [disc regionByDifferenceFromRegion:pathRegion];
        print_region_points(@"difference", difference);
        SKRegion *intersection = [disc regionByIntersectionWithRegion:pathRegion];
        print_region_points(@"intersection", intersection);
        print_region_points(@"union with infinite", [disc regionByUnionWithRegion:infinite]);
        SKRegion *copiedRegion = [disc copy];
        printf("region copy class: %s\n", class_name([copiedRegion class]).UTF8String);
        print_region_points(@"region copy", copiedRegion);
        SKRegion *decodedRegion = round_trip(disc, @[[SKRegion class]]);
        printf("region decoded class: %s\n", decodedRegion ? class_name([decodedRegion class]).UTF8String : "nil");
        if (decodedRegion) {
            print_region_points(@"region decoded", decodedRegion);
        }
        printf("region supportsSecureCoding: %d\n", [SKRegion supportsSecureCoding]);
        report_raise(@"region plain init", ^{
            SKRegion *plainRegion = [[SKRegion alloc] init];
            printf("plain region result: %s\n", plainRegion ? class_name([plainRegion class]).UTF8String : "nil");
            if (plainRegion) {
                print_region_points(@"plain region", plainRegion);
            }
        });
        report_raise(@"region zero radius", ^{
            SKRegion *zero = [[SKRegion alloc] initWithRadius:0];
            print_region_points(@"zero radius", zero);
        });

        SKRegion *emptyRegion = [[SKRegion alloc] init];
        SKRegion *everything = [SKRegion infiniteRegion];
        print_region_points(@"empty then disc intersection", [emptyRegion regionByIntersectionWithRegion:disc]);
        SKRegion *inverseEmpty = [everything inverseRegion];
        print_region_points(@"inverse-empty intersection disc", [inverseEmpty regionByIntersectionWithRegion:disc]);
        print_region_points(@"inverse-empty minus disc", [inverseEmpty regionByDifferenceFromRegion:disc]);
        print_region_points(@"disc minus infinite", [disc regionByDifferenceFromRegion:everything]);
        print_region_points(@"infinite minus disc", [everything regionByDifferenceFromRegion:disc]);
        print_region_points(@"infinite intersection disc", [everything regionByIntersectionWithRegion:disc]);
        print_region_points(@"disc intersection infinite", [disc regionByIntersectionWithRegion:everything]);
        print_region_points(@"empty intersection infinite", [emptyRegion regionByIntersectionWithRegion:everything]);
        print_region_points(@"double inverse of disc", [[disc inverseRegion] inverseRegion]);
        print_region_points(@"empty union inverse-empty", [emptyRegion regionByUnionWithRegion:inverseEmpty]);
        print_region_points(@"inverse-empty union disc", [inverseEmpty regionByUnionWithRegion:disc]);
        print_region_points(@"radius minus five", [[SKRegion alloc] initWithRadius:-5]);
        print_region_points(@"radius half", [[SKRegion alloc] initWithRadius:0.5]);
        print_region_points(@"size zero", [[SKRegion alloc] initWithSize:CGSizeZero]);
        CGMutablePathRef emptyPath = CGPathCreateMutable();
        print_region_points(@"empty path", [[SKRegion alloc] initWithPath:emptyPath]);
        CGPathRelease(emptyPath);
        CGMutablePathRef ellipse = CGPathCreateMutable();
        CGPathAddEllipseInRect(ellipse, NULL, CGRectMake(-10, -10, 20, 20));
        print_region_points(@"ellipse path", [[SKRegion alloc] initWithPath:ellipse]);
        CGPathRelease(ellipse);

        SKReachConstraints *reach = [[SKReachConstraints alloc] init];
        printf("reach class: %s\n", class_name([reach class]).UTF8String);
        printf("reach lower: %s\n", describe_float(reach.lowerAngleLimit));
        printf("reach upper: %s\n", describe_float(reach.upperAngleLimit));
        SKReachConstraints *reachSet = [[SKReachConstraints alloc] initWithLowerAngleLimit:-1.5 upperAngleLimit:2.25];
        printf("reach set lower: %s\n", describe_float(reachSet.lowerAngleLimit));
        printf("reach set upper: %s\n", describe_float(reachSet.upperAngleLimit));
        reachSet.upperAngleLimit = 3;
        printf("reach edited upper: %s\n", describe_float(reachSet.upperAngleLimit));
        printf("reach supportsSecureCoding: %d\n", [SKReachConstraints supportsSecureCoding]);
        printf("reach responds to copy: %d\n", [reachSet respondsToSelector:@selector(copy)]);
        SKReachConstraints *reachDecoded = round_trip(reachSet, @[[SKReachConstraints class]]);
        printf("reach decoded class: %s\n", reachDecoded ? class_name([reachDecoded class]).UTF8String : "nil");
        if (reachDecoded) {
            printf("reach decoded lower: %s\n", describe_float(reachDecoded.lowerAngleLimit));
            printf("reach decoded upper: %s\n", describe_float(reachDecoded.upperAngleLimit));
        }

        SKNode *anchor = [SKNode node];
        SKConstraint *plainConstraint = [[SKConstraint alloc] init];
        printf("constraint plain class: %s\n", class_name([plainConstraint class]).UTF8String);
        printf("constraint plain enabled: %d\n", plainConstraint.enabled);
        printf("constraint plain referenceNode: %s\n", plainConstraint.referenceNode ? "set" : "nil");
        SKConstraint *positionX = [SKConstraint positionX:[SKRange rangeWithLowerLimit:1 upperLimit:2]];
        printf("positionX is SKConstraint: %d enabled %d referenceNode %s\n", [positionX isKindOfClass:[SKConstraint class]], positionX.enabled, positionX.referenceNode ? "set" : "nil");
        SKConstraint *positionY = [SKConstraint positionY:[SKRange rangeWithLowerLimit:1 upperLimit:2]];
        printf("positionY enabled %d referenceNode %s\n", positionY.enabled, positionY.referenceNode ? "set" : "nil");
        SKConstraint *positionXY = [SKConstraint positionX:[SKRange rangeWithLowerLimit:1] Y:[SKRange rangeWithUpperLimit:2]];
        printf("positionXY enabled %d referenceNode %s\n", positionXY.enabled, positionXY.referenceNode ? "set" : "nil");
        SKConstraint *distanceNode = [SKConstraint distance:[SKRange rangeWithConstantValue:3] toNode:anchor];
        printf("distanceNode enabled %d referenceNode %s\n", distanceNode.enabled, distanceNode.referenceNode ? "set" : "nil");
        SKConstraint *distancePoint = [SKConstraint distance:[SKRange rangeWithConstantValue:3] toPoint:CGPointMake(1, 2)];
        printf("distancePoint enabled %d referenceNode %s\n", distancePoint.enabled, distancePoint.referenceNode ? "set" : "nil");
        SKConstraint *distanceInNode = [SKConstraint distance:[SKRange rangeWithConstantValue:3] toPoint:CGPointMake(1, 2) inNode:anchor];
        printf("distanceInNode enabled %d referenceNode %s\n", distanceInNode.enabled, distanceInNode.referenceNode ? "set" : "nil");
        SKConstraint *rotation = [SKConstraint zRotation:[SKRange rangeWithNoLimits]];
        printf("zRotation enabled %d referenceNode %s\n", rotation.enabled, rotation.referenceNode ? "set" : "nil");
        SKConstraint *orientNode = [SKConstraint orientToNode:anchor offset:[SKRange rangeWithConstantValue:0]];
        printf("orientNode enabled %d referenceNode %s\n", orientNode.enabled, orientNode.referenceNode ? "set" : "nil");
        SKConstraint *orientPoint = [SKConstraint orientToPoint:CGPointMake(0, 0) offset:[SKRange rangeWithConstantValue:0]];
        printf("orientPoint enabled %d referenceNode %s\n", orientPoint.enabled, orientPoint.referenceNode ? "set" : "nil");
        SKConstraint *orientInNode = [SKConstraint orientToPoint:CGPointMake(0, 0) inNode:anchor offset:[SKRange rangeWithConstantValue:0]];
        printf("orientInNode enabled %d referenceNode %s\n", orientInNode.enabled, orientInNode.referenceNode ? "set" : "nil");
        positionX.enabled = NO;
        printf("positionX disabled: %d\n", positionX.enabled);
        SKConstraint *withReference = [SKConstraint positionX:[SKRange rangeWithConstantValue:0]];
        withReference.referenceNode = anchor;
        printf("reference set: %s\n", withReference.referenceNode == anchor ? "same" : "other");
        SKConstraint *constraintCopy = [withReference copy];
        printf("constraint copy is SKConstraint: %d\n", [constraintCopy isKindOfClass:[SKConstraint class]]);
        printf("constraint copy enabled: %d\n", constraintCopy.enabled);
        printf("constraint copy referenceNode is the same node: %d\n", constraintCopy.referenceNode == anchor);
        printf("constraint supportsSecureCoding: %d\n", [SKConstraint supportsSecureCoding]);
        SKConstraint *constraintDecoded = round_trip(withReference, @[[SKConstraint class], [SKNode class]]);
        printf("constraint decoded is SKConstraint: %d\n", [constraintDecoded isKindOfClass:[SKConstraint class]]);
        if (constraintDecoded) {
            printf("constraint decoded enabled: %d\n", constraintDecoded.enabled);
            printf("constraint decoded referenceNode: %s\n", constraintDecoded.referenceNode ? class_name([constraintDecoded.referenceNode class]).UTF8String : "nil");
        }
    }
    return 0;
}
