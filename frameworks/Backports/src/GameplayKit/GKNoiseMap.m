#import "RevenantGK.h"
#import <math.h>

@implementation GKNoiseMap {
    GKNoise *_noise;
    vector_double2 _size;
    vector_double2 _origin;
    vector_int2 _sampleCount;
    BOOL _seamless;
    float *_values;
    size_t _count;
}

+ (instancetype)noiseMapWithNoise:(GKNoise *)noise
{
    return [[self alloc] initWithNoise:noise];
}

+ (instancetype)noiseMapWithNoise:(GKNoise *)noise size:(vector_double2)size origin:(vector_double2)origin sampleCount:(vector_int2)sampleCount seamless:(BOOL)seamless
{
    return [[self alloc] initWithNoise:noise size:size origin:origin sampleCount:sampleCount seamless:seamless];
}

- (instancetype)init
{
    return [self initWithNoise:[[GKNoise alloc] init]];
}

- (instancetype)initWithNoise:(GKNoise *)noise
{
    return [self initWithNoise:noise size:(vector_double2){1.0, 1.0} origin:(vector_double2){0.0, 0.0} sampleCount:(vector_int2){100, 100} seamless:NO];
}

- (instancetype)initWithNoise:(GKNoise *)noise size:(vector_double2)size origin:(vector_double2)origin sampleCount:(vector_int2)sampleCount seamless:(BOOL)seamless
{
    if (sampleCount.x < 1 || sampleCount.y < 1) {
        [NSException raise:NSInvalidArgumentException format:@"%@ needs at least one sample on each axis", NSStringFromSelector(_cmd)];
    }
    self = [super init];
    if (self) {
        _noise = noise;
        _size = size;
        _origin = origin;
        _sampleCount = sampleCount;
        _seamless = seamless;
        _count = (size_t)sampleCount.x * (size_t)sampleCount.y;
        _values = malloc(_count * sizeof(float));
        if (!_values) {
            return nil;
        }
        [self revenant_sample];
    }
    return self;
}

- (void)dealloc
{
    free(_values);
}

- (double)revenant_coordinateOf:(int)index count:(int)count origin:(double)origin size:(double)size
{
    if (count <= 1) {
        return origin;
    }
    return origin + (double)index * (size - origin) / (double)(count - 1);
}

- (NSInteger)revenant_clamp:(NSInteger)index count:(int)count
{
    if (index < 0) {
        return 0;
    }
    return index >= count ? count - 1 : index;
}

- (void)revenant_sample
{
    for (int j = 0; j < _sampleCount.y; j++) {
        for (int i = 0; i < _sampleCount.x; i++) {
            double x = [self revenant_coordinateOf:i count:_sampleCount.x origin:_origin.x size:_size.x];
            double y = [self revenant_coordinateOf:j count:_sampleCount.y origin:_origin.y size:_size.y];
            _values[(size_t)j * (size_t)_sampleCount.x + (size_t)i] = [_noise valueAtPosition:(vector_float2){(float)x, (float)y}];
        }
    }
    if (_seamless) {
        for (int j = 0; j < _sampleCount.y; j++) {
            size_t first = (size_t)j * (size_t)_sampleCount.x;
            size_t last = first + (size_t)_sampleCount.x - 1;
            float edge = 0.5f * (_values[first] + _values[last]);
            _values[first] = edge;
            _values[last] = edge;
        }
    }
}

- (vector_double2)size
{
    return _size;
}

- (vector_double2)origin
{
    return _origin;
}

- (vector_int2)sampleCount
{
    return _sampleCount;
}

- (BOOL)isSeamless
{
    return _seamless;
}

- (float)valueAtPosition:(vector_int2)position
{
    NSInteger x = [self revenant_clamp:position.x count:_sampleCount.x];
    NSInteger y = [self revenant_clamp:position.y count:_sampleCount.y];
    return _values[(size_t)y * (size_t)_sampleCount.x + (size_t)x];
}

- (float)interpolatedValueAtPosition:(vector_float2)position
{
    float x = position.x < 0.0f ? 0.0f : (position.x > (float)(_sampleCount.x - 1) ? (float)(_sampleCount.x - 1) : position.x);
    float y = position.y < 0.0f ? 0.0f : (position.y > (float)(_sampleCount.y - 1) ? (float)(_sampleCount.y - 1) : position.y);
    int x0 = (int)floorf(x), y0 = (int)floorf(y);
    int x1 = x0 + 1 < _sampleCount.x ? x0 + 1 : x0;
    int y1 = y0 + 1 < _sampleCount.y ? y0 + 1 : y0;
    float fx = x - (float)x0, fy = y - (float)y0;
    float a = [self valueAtPosition:(vector_int2){x0, y0}];
    float b = [self valueAtPosition:(vector_int2){x1, y0}];
    float c = [self valueAtPosition:(vector_int2){x0, y1}];
    float d = [self valueAtPosition:(vector_int2){x1, y1}];
    float top = a + (b - a) * fx;
    float bottom = c + (d - c) * fx;
    return top + (bottom - top) * fy;
}

- (void)setValue:(float)value atPosition:(vector_int2)position
{
    NSInteger x = [self revenant_clamp:position.x count:_sampleCount.x];
    NSInteger y = [self revenant_clamp:position.y count:_sampleCount.y];
    _values[(size_t)y * (size_t)_sampleCount.x + (size_t)x] = value;
}

@end
