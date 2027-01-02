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

static void print_vec2(const char *label, vector_float2 v)
{
    printf("%s (%.4f, %.4f)\n", label, v.x, v.y);
}

static void print_vec3(const char *label, vector_float3 v)
{
    printf("%s (%.4f, %.4f, %.4f)\n", label, v.x, v.y, v.z);
}

static void print_matrix(const char *label, matrix_float3x3 m)
{
    printf("%s", label);
    for (int c = 0; c < 3; c++) {
        printf(" [%.4f %.4f %.4f]", m.columns[c].x, m.columns[c].y, m.columns[c].z);
    }
    printf("\n");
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
        GKAgent2D *a2 = [[GKAgent2D alloc] init];
        printf("agent2d class %s\n", class_name(a2).UTF8String);
        printf("agent2d is component %d\n", [a2 isKindOfClass:[GKComponent class]]);
        printf("agent2d is agent %d\n", [a2 isKindOfClass:[GKAgent class]]);
        printf("defaults2d mass %.4f radius %.4f speed %.4f maxAcc %.4f maxSpeed %.4f\n", a2.mass, a2.radius, a2.speed, a2.maxAcceleration, a2.maxSpeed);
        printf("defaults2d rotation %.4f behavior %s delegate %s\n", a2.rotation, a2.behavior ? "set" : "nil", a2.delegate ? "set" : "nil");
        print_vec2("defaults2d position", a2.position);
        print_vec2("defaults2d velocity", a2.velocity);
        GKAgent3D *a3 = [[GKAgent3D alloc] init];
        printf("agent3d class %s\n", class_name(a3).UTF8String);
        printf("defaults3d rightHanded %d mass %.4f radius %.4f maxSpeed %.4f\n", a3.rightHanded, a3.mass, a3.radius, a3.maxSpeed);
        print_vec3("defaults3d position", a3.position);
        print_vec3("defaults3d velocity", a3.velocity);
        print_matrix("defaults3d rotation", a3.rotation);
        printf("supportsSecureCoding 2d %d 3d %d\n", [GKAgent2D supportsSecureCoding], [GKAgent3D supportsSecureCoding]);

        a2.position = (vector_float2){3.0f, 4.0f};
        a2.rotation = 0.25f;
        a2.maxSpeed = 2.0f;
        a2.speed = 1.5f;
        print_vec2("speed set position", a2.position);
        print_vec2("speed set velocity", a2.velocity);
        printf("speed set speed %.4f rotation %.4f\n", a2.speed, a2.rotation);

        GKAgent2D *target = [[GKAgent2D alloc] init];
        target.position = (vector_float2){0.0f, 10.0f};
        GKAgent2D *walker = [[GKAgent2D alloc] init];
        walker.maxSpeed = 2.0f;
        walker.maxAcceleration = 1.0f;
        walker.behavior = [GKBehavior behaviorWithGoal:[GKGoal goalToSeekAgent:target] weight:1.0f];
        float previous = INFINITY;
        int closer = 1, bounded = 1;
        for (int step = 0; step < 4; step++) {
            [walker updateWithDeltaTime:0.5];
            float distance = fabsf(target.position.y - walker.position.y);
            closer = closer && distance < previous;
            bounded = bounded && walker.speed <= walker.maxSpeed + 1e-4f;
            previous = distance;
        }
        printf("seek approaches the target %d\n", closer);
        printf("seek speed stays within maxSpeed %d\n", bounded);
        printf("seek ends ahead of the start %d\n", walker.position.y > 0.0f);

        GKCompositeBehavior *composite = [GKCompositeBehavior behaviorWithBehaviors:@[walker.behavior]];
        printf("composite class %s behaviorCount %ld goalCount %ld\n", class_name(composite).UTF8String, (long)composite.behaviorCount, (long)composite.goalCount);
        printf("composite default weight %.4f\n", [composite weightForBehavior:walker.behavior]);
        GKBehavior *plain = [GKBehavior behaviorWithGoal:[GKGoal goalToWander:1.0f] weight:1.0f];
        GKCompositeBehavior *weighted = [GKCompositeBehavior behaviorWithBehaviors:@[plain] andWeights:@[@0.5]];
        printf("composite weight 0.5 %.4f count %ld\n", [weighted weightForBehavior:plain], (long)weighted.behaviorCount);
        printf("composite subscript class %s\n", class_name(weighted[0]).UTF8String);
        [weighted setWeight:2.0f forBehavior:plain];
        printf("composite set weight %.4f\n", [weighted weightForBehavior:plain]);
        printf("composite object for key %s\n", [weighted objectForKeyedSubscript:plain] ? "set" : "nil");
        [weighted removeBehavior:plain];
        printf("composite after remove count %ld\n", (long)weighted.behaviorCount);
        [weighted setWeight:1.0f forBehavior:plain];
        [weighted removeAllBehaviors];
        printf("composite after removeAll count %ld\n", (long)weighted.behaviorCount);
        raise_check("composite nil behaviour", ^{
            [weighted setWeight:1.0f forBehavior:nil];
        });
        printf("composite unknown weight %.4f\n", [weighted weightForBehavior:plain]);
        raise_check("composite subscript out of range", ^{
            (void)weighted[5];
        });
        raise_check("composite mismatched weights", ^{
            (void)[GKCompositeBehavior behaviorWithBehaviors:@[plain, plain] andWeights:@[@1.0]];
        });
        GKBehavior *copy = [weighted copy];
        printf("composite copy class %s goalCount %ld\n", class_name(copy).UTF8String, (long)copy.goalCount);
        printf("composite is behavior %d\n", [composite isKindOfClass:[GKBehavior class]]);

        GKAgent2D *source = [[GKAgent2D alloc] init];
        source.rotation = 0.75f;
        NSData *archive = [NSKeyedArchiver archivedDataWithRootObject:source];
        GKAgent2D *restored = [NSKeyedUnarchiver unarchiveObjectWithData:archive];
        printf("restored class %s rotation %.4f\n", class_name(restored).UTF8String, restored.rotation);
        printf("supportsSecureCoding behaviour %d\n", [GKAgent supportsSecureCoding]);
    }
    return 0;
}
