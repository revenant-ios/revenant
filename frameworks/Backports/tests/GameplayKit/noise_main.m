#import <Foundation/Foundation.h>
#import <GameplayKit/GameplayKit.h>

static void print_values(const char *label, GKNoise *noise, const double points[][2], int count)
{
    printf("%s:", label);
    for (int index = 0; index < count; index++) {
        printf(" %.4f", [noise valueAtPosition:(vector_float2){(float)points[index][0], (float)points[index][1]}]);
    }
    printf("\n");
}

static void print_map(const char *label, GKNoiseMap *map)
{
    printf("%s:", label);
    for (int j = 0; j < map.sampleCount.y; j++) {
        for (int i = 0; i < map.sampleCount.x; i++) {
            printf(" %.4f", [map valueAtPosition:(vector_int2){i, j}]);
        }
        printf(" |");
    }
    printf("\n");
}

static int within_range(GKNoiseSource *source, int samples)
{
    GKNoise *noise = [GKNoise noiseWithNoiseSource:source];
    int inside = 1;
    for (int index = 0; index < samples; index++) {
        float x = (float)(index % 17) * 0.37f - 2.1f;
        float y = (float)(index / 17) * 0.29f - 1.3f;
        float value = [noise valueAtPosition:(vector_float2){x, y}];
        if (value < -1.0001f || value > 1.0001f) {
            inside = 0;
        }
    }
    return inside;
}

static int deterministic(GKNoiseSource *first, GKNoiseSource *second)
{
    GKNoise *a = [GKNoise noiseWithNoiseSource:first];
    GKNoise *b = [GKNoise noiseWithNoiseSource:second];
    for (int index = 0; index < 40; index++) {
        vector_float2 p = (vector_float2){(float)index * 0.173f, (float)index * -0.061f + 0.5f};
        if ([a valueAtPosition:p] != [b valueAtPosition:p]) {
            return 0;
        }
    }
    return 1;
}

static int continuous(GKNoiseSource *source)
{
    GKNoise *noise = [GKNoise noiseWithNoiseSource:source];
    for (int index = 0; index < 200; index++) {
        vector_float2 p = (vector_float2){(float)index * 0.0317f - 3.0f, (float)index * 0.0211f - 2.0f};
        vector_float2 q = (vector_float2){p.x + 0.0005f, p.y};
        float difference = fabsf([noise valueAtPosition:p] - [noise valueAtPosition:q]);
        if (difference > 0.05f) {
            return 0;
        }
    }
    return 1;
}

int main(void)
{
    @autoreleasepool {
        const double points[][2] = {{0.5, 0.5}, {1.5, 0.5}, {0.25, 0.75}, {2.3, 1.7}, {0.9, 0.1}, {3.2, -1.4}, {-0.5, 0.5}, {0.0, 0.0}, {1.0, 1.0}, {0.3, 2.9}};
        GKNoiseSource *checker = [GKCheckerboardNoiseSource checkerboardNoiseWithSquareSize:1.0];
        GKNoiseSource *checkerTwo = [GKCheckerboardNoiseSource checkerboardNoiseWithSquareSize:2.0];
        GKNoiseSource *cylinders = [GKCylindersNoiseSource cylindersNoiseWithFrequency:1.0];
        GKNoiseSource *cylindersHalf = [GKCylindersNoiseSource cylindersNoiseWithFrequency:0.5];
        GKNoiseSource *spheres = [GKSpheresNoiseSource spheresNoiseWithFrequency:1.0];
        GKNoiseSource *spheresTwo = [GKSpheresNoiseSource spheresNoiseWithFrequency:2.0];
        GKNoiseSource *constant = [GKConstantNoiseSource constantNoiseWithValue:0.25];
        print_values("checkerboard 1", [GKNoise noiseWithNoiseSource:checker], points, 10);
        print_values("checkerboard 2", [GKNoise noiseWithNoiseSource:checkerTwo], points, 10);
        print_values("cylinders 1", [GKNoise noiseWithNoiseSource:cylinders], points, 10);
        print_values("cylinders 0.5", [GKNoise noiseWithNoiseSource:cylindersHalf], points, 10);
        print_values("spheres 1", [GKNoise noiseWithNoiseSource:spheres], points, 10);
        print_values("spheres 2", [GKNoise noiseWithNoiseSource:spheresTwo], points, 10);
        print_values("constant", [GKNoise noiseWithNoiseSource:constant], points, 10);
        printf("default noise value %.4f\n", [[[GKNoise alloc] init] valueAtPosition:(vector_float2){0.3f, 0.7f}]);

        GKNoise *moved = [GKNoise noiseWithNoiseSource:checker];
        [moved moveBy:(vector_double3){1.0, 0.0, 0.0}];
        print_values("checkerboard moved x by 1", moved, points, 10);
        GKNoise *scaled = [GKNoise noiseWithNoiseSource:checker];
        [scaled scaleBy:(vector_double3){2.0, 2.0, 2.0}];
        print_values("checkerboard scaled by 2", scaled, points, 10);
        GKNoise *inverted = [GKNoise noiseWithNoiseSource:checker];
        [inverted invert];
        print_values("checkerboard inverted", inverted, points, 10);
        GKNoise *absolute = [GKNoise noiseWithNoiseSource:[GKConstantNoiseSource constantNoiseWithValue:-0.5]];
        [absolute applyAbsoluteValue];
        print_values("absolute of -0.5", absolute, points, 1);
        GKNoise *added = [GKNoise noiseWithNoiseSource:[GKConstantNoiseSource constantNoiseWithValue:0.5]];
        [added addWithNoise:[GKNoise noiseWithNoiseSource:[GKConstantNoiseSource constantNoiseWithValue:0.25]]];
        print_values("0.5 plus 0.25", added, points, 1);
        [added clampWithLowerBound:-1.0 upperBound:0.6];
        print_values("then clamped to 0.6", added, points, 1);
        GKNoise *multiplied = [GKNoise noiseWithNoiseSource:[GKConstantNoiseSource constantNoiseWithValue:0.5]];
        [multiplied multiplyWithNoise:[GKNoise noiseWithNoiseSource:[GKConstantNoiseSource constantNoiseWithValue:-0.5]]];
        print_values("0.5 times -0.5", multiplied, points, 1);
        GKNoise *lower = [GKNoise noiseWithNoiseSource:[GKConstantNoiseSource constantNoiseWithValue:0.5]];
        [lower minimumWithNoise:[GKNoise noiseWithNoiseSource:[GKConstantNoiseSource constantNoiseWithValue:0.125]]];
        print_values("minimum of 0.5 and 0.125", lower, points, 1);
        GKNoise *upper = [GKNoise noiseWithNoiseSource:[GKConstantNoiseSource constantNoiseWithValue:0.5]];
        [upper maximumWithNoise:[GKNoise noiseWithNoiseSource:[GKConstantNoiseSource constantNoiseWithValue:0.125]]];
        print_values("maximum of 0.5 and 0.125", upper, points, 1);
        GKNoise *squared = [GKNoise noiseWithNoiseSource:[GKConstantNoiseSource constantNoiseWithValue:0.5]];
        [squared raiseToPower:2.0];
        print_values("0.5 squared", squared, points, 1);

        GKNoiseMap *map = [GKNoiseMap noiseMapWithNoise:[GKNoise noiseWithNoiseSource:checker]];
        printf("map defaults size %.4f %.4f origin %.4f %.4f count %d %d seamless %d\n", map.size.x, map.size.y, map.origin.x, map.origin.y, map.sampleCount.x, map.sampleCount.y, map.isSeamless);
        GKNoiseMap *grid = [GKNoiseMap noiseMapWithNoise:[GKNoise noiseWithNoiseSource:checker] size:(vector_double2){4.0, 4.0} origin:(vector_double2){0.0, 0.0} sampleCount:(vector_int2){4, 4} seamless:NO];
        print_map("checkerboard grid", grid);
        printf("grid interpolated (1.5, 1.5) %.4f\n", [grid interpolatedValueAtPosition:(vector_float2){1.5f, 1.5f}]);
        printf("grid interpolated (0.5, 2.25) %.4f\n", [grid interpolatedValueAtPosition:(vector_float2){0.5f, 2.25f}]);
        [grid setValue:0.75f atPosition:(vector_int2){2, 3}];
        printf("grid after set %.4f\n", [grid valueAtPosition:(vector_int2){2, 3}]);
        GKNoiseMap *shifted = [GKNoiseMap noiseMapWithNoise:[GKNoise noiseWithNoiseSource:cylinders] size:(vector_double2){2.0, 2.0} origin:(vector_double2){0.5, 0.5} sampleCount:(vector_int2){3, 2} seamless:NO];
        print_map("cylinders shifted", shifted);
        @try {
            (void)[grid valueAtPosition:(vector_int2){4, 0}];
            printf("map out of range: no exception\n");
        } @catch (NSException *exception) {
            printf("map out of range: raised %s\n", exception.name.UTF8String);
        }

        printf("perlin in range %d\n", within_range([GKPerlinNoiseSource perlinNoiseSourceWithFrequency:1.0 octaveCount:3 persistence:0.5 lacunarity:2.0 seed:7], 400));
        printf("billow in range %d\n", within_range([GKBillowNoiseSource billowNoiseSourceWithFrequency:1.0 octaveCount:3 persistence:0.5 lacunarity:2.0 seed:7], 400));
        printf("ridged in range %d\n", within_range([GKRidgedNoiseSource ridgedNoiseSourceWithFrequency:1.0 octaveCount:3 lacunarity:2.0 seed:7], 400));
        printf("voronoi in range %d\n", within_range([GKVoronoiNoiseSource voronoiNoiseWithFrequency:1.0 displacement:1.0 distanceEnabled:YES seed:7], 400));
        printf("perlin continuous %d\n", continuous([GKPerlinNoiseSource perlinNoiseSourceWithFrequency:1.0 octaveCount:3 persistence:0.5 lacunarity:2.0 seed:7]));
        printf("perlin same seed same values %d\n", deterministic([GKPerlinNoiseSource perlinNoiseSourceWithFrequency:1.0 octaveCount:3 persistence:0.5 lacunarity:2.0 seed:7], [GKPerlinNoiseSource perlinNoiseSourceWithFrequency:1.0 octaveCount:3 persistence:0.5 lacunarity:2.0 seed:7]));
        GKNoise *seedA = [GKNoise noiseWithNoiseSource:[GKPerlinNoiseSource perlinNoiseSourceWithFrequency:1.0 octaveCount:3 persistence:0.5 lacunarity:2.0 seed:7]];
        GKNoise *seedB = [GKNoise noiseWithNoiseSource:[GKPerlinNoiseSource perlinNoiseSourceWithFrequency:1.0 octaveCount:3 persistence:0.5 lacunarity:2.0 seed:8]];
        int differ = 0;
        for (int index = 0; index < 40; index++) {
            vector_float2 p = (vector_float2){(float)index * 0.21f, (float)index * 0.13f};
            if ([seedA valueAtPosition:p] != [seedB valueAtPosition:p]) {
                differ = 1;
            }
        }
        printf("perlin seeds differ %d\n", differ);
        GKNoise *component = [GKNoise noiseWithComponentNoises:@[[GKNoise noiseWithNoiseSource:constant], [GKNoise noiseWithNoiseSource:[GKConstantNoiseSource constantNoiseWithValue:-0.5]]] selectionNoise:[GKNoise noiseWithNoiseSource:[GKConstantNoiseSource constantNoiseWithValue:0.9]]];
        print_values("component picks by selection", component, points, 1);
        GKNoise *lowSelection = [GKNoise noiseWithNoiseSource:[GKConstantNoiseSource constantNoiseWithValue:-0.9]];
        GKNoise *pick = [GKNoise noiseWithComponentNoises:@[[GKNoise noiseWithNoiseSource:constant], [GKNoise noiseWithNoiseSource:[GKConstantNoiseSource constantNoiseWithValue:-0.5]]] selectionNoise:lowSelection];
        print_values("component picks low selection", pick, points, 1);
    }
    return 0;
}
