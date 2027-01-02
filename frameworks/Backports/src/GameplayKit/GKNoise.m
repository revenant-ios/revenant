#import "RevenantGK.h"
#import <math.h>

typedef double (^RevenantGKSampler)(double x, double y, double z);

static uint32_t RevenantGKLatticeHash(int64_t x, int64_t y, int64_t z, int32_t seed)
{
    uint32_t h = (uint32_t)seed * 0x9E3779B1u;
    h ^= (uint32_t)x * 0x85EBCA6Bu;
    h = (h << 13) | (h >> 19);
    h ^= (uint32_t)y * 0xC2B2AE35u;
    h = (h << 17) | (h >> 15);
    h ^= (uint32_t)z * 0x27D4EB2Fu;
    h ^= h >> 15;
    h *= 0x2C1B3C6Du;
    h ^= h >> 12;
    h *= 0x297A2D39u;
    h ^= h >> 15;
    return h;
}

static double RevenantGKFade(double t)
{
    return t * t * t * (t * (t * 6.0 - 15.0) + 10.0);
}

static double RevenantGKGradient(int64_t ix, int64_t iy, int64_t iz, double dx, double dy, double dz, int32_t seed)
{
    static const int8_t table[12][3] = {
        {1, 1, 0}, {-1, 1, 0}, {1, -1, 0}, {-1, -1, 0},
        {1, 0, 1}, {-1, 0, 1}, {1, 0, -1}, {-1, 0, -1},
        {0, 1, 1}, {0, -1, 1}, {0, 1, -1}, {0, -1, -1}
    };
    uint32_t h = RevenantGKLatticeHash(ix, iy, iz, seed) % 12u;
    return table[h][0] * dx + table[h][1] * dy + table[h][2] * dz;
}

static double RevenantGKGradientNoise(double x, double y, double z, int32_t seed)
{
    double fx = floor(x), fy = floor(y), fz = floor(z);
    int64_t ix = (int64_t)fx, iy = (int64_t)fy, iz = (int64_t)fz;
    double u = x - fx, v = y - fy, w = z - fz;
    double su = RevenantGKFade(u), sv = RevenantGKFade(v), sw = RevenantGKFade(w);
    double corners[2][2][2];
    for (int i = 0; i < 2; i++) {
        for (int j = 0; j < 2; j++) {
            for (int k = 0; k < 2; k++) {
                corners[i][j][k] = RevenantGKGradient(ix + i, iy + j, iz + k, u - i, v - j, w - k, seed);
            }
        }
    }
    double x00 = corners[0][0][0] + su * (corners[1][0][0] - corners[0][0][0]);
    double x10 = corners[0][1][0] + su * (corners[1][1][0] - corners[0][1][0]);
    double x01 = corners[0][0][1] + su * (corners[1][0][1] - corners[0][0][1]);
    double x11 = corners[0][1][1] + su * (corners[1][1][1] - corners[0][1][1]);
    double y0 = x00 + sv * (x10 - x00);
    double y1 = x01 + sv * (x11 - x01);
    return y0 + sw * (y1 - y0);
}

static double RevenantGKClamp(double value, double lower, double upper)
{
    return value < lower ? lower : (value > upper ? upper : value);
}

static double RevenantGKCoherent(GKCoherentNoiseSource *source, double x, double y, double z)
{
    double frequency = source.frequency;
    NSInteger octaves = source.octaveCount > 0 ? source.octaveCount : 1;
    double amplitude = 1.0, total = 0.0, sum = 0.0;
    BOOL perlin = [source isKindOfClass:[GKPerlinNoiseSource class]];
    BOOL billow = [source isKindOfClass:[GKBillowNoiseSource class]];
    BOOL ridged = [source isKindOfClass:[GKRidgedNoiseSource class]];
    double persistence = 0.5;
    if (perlin) {
        persistence = [(GKPerlinNoiseSource *)source persistence];
    } else if (billow) {
        persistence = [(GKBillowNoiseSource *)source persistence];
    }
    for (NSInteger octave = 0; octave < octaves; octave++) {
        double g = RevenantGKGradientNoise(x * frequency, y * frequency, z * frequency, source.seed + (int32_t)octave);
        double term;
        if (billow) {
            term = 2.0 * fabs(g) - 1.0;
        } else if (ridged) {
            term = 1.0 - fabs(g);
            term *= term;
        } else {
            term = g;
        }
        sum += amplitude * term;
        total += amplitude;
        amplitude *= persistence;
        frequency *= source.lacunarity;
    }
    return total > 0.0 ? sum / total : 0.0;
}

static double RevenantGKVoronoi(GKVoronoiNoiseSource *source, double x, double y, double z)
{
    double f = source.frequency;
    double px = x * f, py = y * f, pz = z * f;
    int64_t cx = (int64_t)floor(px), cy = (int64_t)floor(py), cz = (int64_t)floor(pz);
    double best = INFINITY;
    double bestValue = 0.0;
    for (int64_t i = -1; i <= 1; i++) {
        for (int64_t j = -1; j <= 1; j++) {
            for (int64_t k = -1; k <= 1; k++) {
                int64_t ix = cx + i, iy = cy + j, iz = cz + k;
                uint32_t h1 = RevenantGKLatticeHash(ix, iy, iz, source.seed);
                uint32_t h2 = RevenantGKLatticeHash(iy, iz, ix, source.seed + 1);
                uint32_t h3 = RevenantGKLatticeHash(iz, ix, iy, source.seed + 2);
                double fx = (double)ix + (double)h1 / 4294967296.0;
                double fy = (double)iy + (double)h2 / 4294967296.0;
                double fz = (double)iz + (double)h3 / 4294967296.0;
                double dx = fx - px, dy = fy - py, dz = fz - pz;
                double distance = sqrt(dx * dx + dy * dy + dz * dz);
                if (distance < best) {
                    best = distance;
                    bestValue = (double)h1 / 4294967296.0;
                }
            }
        }
    }
    double raw = [source isDistanceEnabled] ? best : bestValue;
    double shaped = raw * source.displacement;
    return RevenantGKClamp(shaped * 2.0 - 1.0, -1.0, 1.0);
}

static double RevenantGKSourceValue(GKNoiseSource *source, double x, double y, double z)
{
    if ([source isKindOfClass:[GKCoherentNoiseSource class]]) {
        return RevenantGKCoherent((GKCoherentNoiseSource *)source, x, y, z);
    }
    if ([source isKindOfClass:[GKVoronoiNoiseSource class]]) {
        return RevenantGKVoronoi((GKVoronoiNoiseSource *)source, x, y, z);
    }
    if ([source isKindOfClass:[GKConstantNoiseSource class]]) {
        return [(GKConstantNoiseSource *)source value];
    }
    if ([source isKindOfClass:[GKCheckerboardNoiseSource class]]) {
        double size = [(GKCheckerboardNoiseSource *)source squareSize];
        int64_t parity = (int64_t)floor(x / size) + (int64_t)floor(y / size) + (int64_t)floor(z / size);
        return (parity & 1) ? -1.0 : 1.0;
    }
    if ([source isKindOfClass:[GKSpheresNoiseSource class]]) {
        double f = [(GKSpheresNoiseSource *)source frequency];
        double distance = sqrt(x * x + y * y + z * z) * f;
        double fraction = distance - floor(distance);
        double nearest = fraction < 1.0 - fraction ? fraction : 1.0 - fraction;
        return 1.0 - 4.0 * nearest;
    }
    if ([source isKindOfClass:[GKCylindersNoiseSource class]]) {
        double f = [(GKCylindersNoiseSource *)source frequency];
        double distance = sqrt(x * x + y * y) * f;
        double fraction = distance - floor(distance);
        double nearest = fraction < 1.0 - fraction ? fraction : 1.0 - fraction;
        return 1.0 - 4.0 * nearest;
    }
    return 0.0;
}

@implementation GKNoise {
    RevenantGKSampler _sample;
    NSDictionary<NSNumber *, SKColor *> *_gradientColors;
}

+ (instancetype)noiseWithNoiseSource:(GKNoiseSource *)noiseSource
{
    return [[self alloc] initWithNoiseSource:noiseSource];
}

+ (instancetype)noiseWithNoiseSource:(GKNoiseSource *)noiseSource gradientColors:(NSDictionary<NSNumber *, SKColor *> *)gradientColors
{
    return [[self alloc] initWithNoiseSource:noiseSource gradientColors:gradientColors];
}

+ (instancetype)noiseWithComponentNoises:(NSArray<GKNoise *> *)noises selectionNoise:(GKNoise *)selectionNoise
{
    GKNoise *noise = [[self alloc] init];
    [noise revenant_setComponents:noises selection:selectionNoise boundaries:nil blends:nil];
    return noise;
}

+ (instancetype)noiseWithComponentNoises:(NSArray<GKNoise *> *)noises selectionNoise:(GKNoise *)selectionNoise componentBoundaries:(NSArray<NSNumber *> *)componentBoundaries boundaryBlendDistances:(NSArray<NSNumber *> *)blendDistances
{
    GKNoise *noise = [[self alloc] init];
    [noise revenant_setComponents:noises selection:selectionNoise boundaries:componentBoundaries blends:blendDistances];
    return noise;
}

- (instancetype)init
{
    return [self initWithNoiseSource:[GKConstantNoiseSource constantNoiseWithValue:0.0] gradientColors:@{}];
}

- (instancetype)initWithNoiseSource:(GKNoiseSource *)noiseSource
{
    return [self initWithNoiseSource:noiseSource gradientColors:@{}];
}

- (instancetype)initWithNoiseSource:(GKNoiseSource *)noiseSource gradientColors:(NSDictionary<NSNumber *, SKColor *> *)gradientColors
{
    self = [super init];
    if (self) {
        GKNoiseSource *source = noiseSource;
        _sample = ^double(double x, double y, double z) {
            return source ? RevenantGKSourceValue(source, x, y, z) : 0.0;
        };
        _gradientColors = [gradientColors copy];
    }
    return self;
}

- (void)revenant_setComponents:(NSArray<GKNoise *> *)noises selection:(GKNoise *)selection boundaries:(NSArray<NSNumber *> *)boundaries blends:(NSArray<NSNumber *> *)blends
{
    NSArray<GKNoise *> *components = [noises copy];
    NSArray<NSNumber *> *edges = [boundaries copy];
    NSArray<NSNumber *> *widths = [blends copy];
    NSUInteger count = [components count];
    _sample = ^double(double x, double y, double z) {
        if (count == 0) {
            return 0.0;
        }
        double s = [selection revenant_sampleX:x y:y z:z];
        if (!edges) {
            double scaled = (s + 1.0) / 2.0 * (double)count;
            NSInteger index = (NSInteger)floor(scaled);
            index = index < 0 ? 0 : (index >= (NSInteger)count ? (NSInteger)count - 1 : index);
            return [components[(NSUInteger)index] revenant_sampleX:x y:y z:z];
        }
        NSUInteger index = 0;
        while (index < [edges count] && s >= [edges[index] doubleValue]) {
            index++;
        }
        double value = [components[index] revenant_sampleX:x y:y z:z];
        if (index < [edges count] && index < [widths count]) {
            double edge = [edges[index] doubleValue];
            double width = [widths[index] doubleValue];
            if (width > 0.0 && s > edge - width / 2.0) {
                double t = (s - (edge - width / 2.0)) / width;
                t = RevenantGKClamp(t, 0.0, 1.0);
                double next = [components[index + 1] revenant_sampleX:x y:y z:z];
                value = value + (next - value) * t;
            }
        }
        return value;
    };
}

- (double)revenant_sampleX:(double)x y:(double)y z:(double)z
{
    return _sample(x, y, z);
}

- (NSDictionary<NSNumber *, SKColor *> *)gradientColors
{
    return _gradientColors;
}

- (void)setGradientColors:(NSDictionary<NSNumber *, SKColor *> *)gradientColors
{
    _gradientColors = [gradientColors copy];
}

- (float)valueAtPosition:(vector_float2)position
{
    return (float)_sample(position.x, position.y, 0.0);
}

- (void)revenant_replace:(RevenantGKSampler)next
{
    _sample = next;
}

- (void)applyAbsoluteValue
{
    RevenantGKSampler previous = _sample;
    [self revenant_replace:^double(double x, double y, double z) {
        return fabs(previous(x, y, z));
    }];
}

- (void)clampWithLowerBound:(double)lowerBound upperBound:(double)upperBound
{
    RevenantGKSampler previous = _sample;
    [self revenant_replace:^double(double x, double y, double z) {
        return RevenantGKClamp(previous(x, y, z), lowerBound, upperBound);
    }];
}

- (void)raiseToPower:(double)power
{
    RevenantGKSampler previous = _sample;
    [self revenant_replace:^double(double x, double y, double z) {
        return pow(previous(x, y, z), power);
    }];
}

- (void)invert
{
    RevenantGKSampler previous = _sample;
    [self revenant_replace:^double(double x, double y, double z) {
        return -previous(x, y, z);
    }];
}

- (void)applyTurbulenceWithFrequency:(double)frequency power:(double)power roughness:(int)roughness seed:(int32_t)seed
{
    RevenantGKSampler previous = _sample;
    int octaves = roughness > 0 ? roughness : 1;
    [self revenant_replace:^double(double x, double y, double z) {
        double dx = 0.0, dy = 0.0, dz = 0.0, f = frequency, a = 1.0;
        for (int octave = 0; octave < octaves; octave++) {
            dx += a * RevenantGKGradientNoise(x * f, y * f, z * f, seed);
            dy += a * RevenantGKGradientNoise(x * f + 31.7, y * f + 11.3, z * f + 5.1, seed + 1);
            dz += a * RevenantGKGradientNoise(x * f + 7.9, y * f + 23.1, z * f + 17.3, seed + 2);
            f *= 2.0;
            a *= 0.5;
        }
        return previous(x + power * dx, y + power * dy, z + power * dz);
    }];
}

- (void)remapValuesToCurveWithControlPoints:(NSDictionary<NSNumber *, NSNumber *> *)controlPoints
{
    NSArray<NSNumber *> *keys = [[controlPoints allKeys] sortedArrayUsingSelector:@selector(compare:)];
    RevenantGKSampler previous = _sample;
    [self revenant_replace:^double(double x, double y, double z) {
        double v = previous(x, y, z);
        if ([keys count] == 0) {
            return v;
        }
        if (v <= [keys[0] doubleValue]) {
            return [controlPoints[keys[0]] doubleValue];
        }
        for (NSUInteger index = 1; index < [keys count]; index++) {
            double hi = [keys[index] doubleValue];
            if (v <= hi) {
                double lo = [keys[index - 1] doubleValue];
                double t = hi > lo ? (v - lo) / (hi - lo) : 0.0;
                double a = [controlPoints[keys[index - 1]] doubleValue];
                double b = [controlPoints[keys[index]] doubleValue];
                return a + (b - a) * t;
            }
        }
        return [controlPoints[[keys lastObject]] doubleValue];
    }];
}

- (void)remapValuesToTerracesWithPeaks:(NSArray<NSNumber *> *)peakInputValues terracesInverted:(BOOL)inverted
{
    NSArray<NSNumber *> *peaks = [peakInputValues sortedArrayUsingSelector:@selector(compare:)];
    RevenantGKSampler previous = _sample;
    [self revenant_replace:^double(double x, double y, double z) {
        double v = previous(x, y, z);
        if ([peaks count] == 0) {
            return v;
        }
        double nearest = [peaks[0] doubleValue];
        for (NSNumber *peak in peaks) {
            if (fabs(v - [peak doubleValue]) < fabs(v - nearest)) {
                nearest = [peak doubleValue];
            }
        }
        return inverted ? -nearest : nearest;
    }];
}

- (void)moveBy:(vector_double3)delta
{
    RevenantGKSampler previous = _sample;
    [self revenant_replace:^double(double x, double y, double z) {
        return previous(x - delta.x, y - delta.y, z - delta.z);
    }];
}

- (void)scaleBy:(vector_double3)factor
{
    RevenantGKSampler previous = _sample;
    [self revenant_replace:^double(double x, double y, double z) {
        return previous(x * factor.x, y * factor.y, z * factor.z);
    }];
}

- (void)rotateBy:(vector_double3)radians
{
    RevenantGKSampler previous = _sample;
    [self revenant_replace:^double(double x, double y, double z) {
        double cx = cos(-radians.x), sx = sin(-radians.x);
        double cy = cos(-radians.y), sy = sin(-radians.y);
        double cz = cos(-radians.z), sz = sin(-radians.z);
        double y1 = cx * y - sx * z, z1 = sx * y + cx * z;
        double x1 = x;
        double x2 = cy * x1 + sy * z1, z2 = -sy * x1 + cy * z1;
        double y2 = y1;
        double x3 = cz * x2 - sz * y2, y3 = sz * x2 + cz * y2;
        return previous(x3, y3, z2);
    }];
}

- (void)addWithNoise:(GKNoise *)noise
{
    RevenantGKSampler previous = _sample;
    [self revenant_replace:^double(double x, double y, double z) {
        return previous(x, y, z) + [noise revenant_sampleX:x y:y z:z];
    }];
}

- (void)multiplyWithNoise:(GKNoise *)noise
{
    RevenantGKSampler previous = _sample;
    [self revenant_replace:^double(double x, double y, double z) {
        return previous(x, y, z) * [noise revenant_sampleX:x y:y z:z];
    }];
}

- (void)minimumWithNoise:(GKNoise *)noise
{
    RevenantGKSampler previous = _sample;
    [self revenant_replace:^double(double x, double y, double z) {
        return fmin(previous(x, y, z), [noise revenant_sampleX:x y:y z:z]);
    }];
}

- (void)maximumWithNoise:(GKNoise *)noise
{
    RevenantGKSampler previous = _sample;
    [self revenant_replace:^double(double x, double y, double z) {
        return fmax(previous(x, y, z), [noise revenant_sampleX:x y:y z:z]);
    }];
}

- (void)raiseToPowerWithNoise:(GKNoise *)noise
{
    RevenantGKSampler previous = _sample;
    [self revenant_replace:^double(double x, double y, double z) {
        return pow(previous(x, y, z), [noise revenant_sampleX:x y:y z:z]);
    }];
}

- (void)displaceXWithNoise:(GKNoise *)xDisplacementNoise yWithNoise:(GKNoise *)yDisplacementNoise zWithNoise:(GKNoise *)zDisplacementNoise
{
    RevenantGKSampler previous = _sample;
    [self revenant_replace:^double(double x, double y, double z) {
        double dx = [xDisplacementNoise revenant_sampleX:x y:y z:z];
        double dy = [yDisplacementNoise revenant_sampleX:x y:y z:z];
        double dz = [zDisplacementNoise revenant_sampleX:x y:y z:z];
        return previous(x + dx, y + dy, z + dz);
    }];
}

@end
