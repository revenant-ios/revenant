#import <ModelIO/ModelIO.h>
#import <CoreGraphics/CoreGraphics.h>
#import <simd/simd.h>
#import <math.h>

#pragma clang diagnostic ignored "-Wobjc-missing-property-synthesis"

typedef NS_ENUM(NSUInteger, RevenantMDLLightKind) {
    RevenantMDLLightKindAmbient = 1,
    RevenantMDLLightKindDirectional = 2,
    RevenantMDLLightKindSpot = 3,
    RevenantMDLLightKindPoint = 4
};

@interface RevenantMDLColorBox : NSObject
@property (nonatomic, assign) CGColorRef color;
@end

@implementation RevenantMDLColorBox

- (void)dealloc
{
    CGColorRelease(_color);
}

@end

static CGColorSpaceRef RevenantMDLDeviceRGB(void)
{
    static CGColorSpaceRef space = NULL;
    if (!space) {
        space = CGColorSpaceCreateDeviceRGB();
    }
    return space;
}

static CGColorRef RevenantMDLOwnedColorUntilPoolDrains(CGColorRef owned)
{
    RevenantMDLColorBox *__autoreleasing box = [[RevenantMDLColorBox alloc] init];
    box.color = owned;
    return box.color;
}

static CGColorRef RevenantMDLColorCreate(CGColorSpaceRef colorSpace, const CGFloat *components, size_t count)
{
    CGColorSpaceRef space = colorSpace ? CGColorSpaceRetain(colorSpace) : CGColorSpaceCreateDeviceRGB();
    CGColorRef color = CGColorCreate(space, components);
    CGColorSpaceRelease(space);
    return color;
}

static CGFloat RevenantMDLGammaEncode(CGFloat value)
{
    if (value <= 0.0031308) {
        return 12.92 * value;
    }
    return 1.055 * pow(value, 1.0 / 2.4) - 0.055;
}

static double RevenantMDLCIEFit(double wavelength, double mu, double sigmaLow, double sigmaHigh)
{
    double sigma = wavelength < mu ? sigmaLow : sigmaHigh;
    double t = (wavelength - mu) / sigma;
    return exp(-0.5 * t * t);
}

static void RevenantMDLBlackbodyRGB(double kelvin, CGFloat rgb[3])
{
    double x = 0.0, y = 0.0, z = 0.0;
    const double h = 6.62607015e-34, c = 299792458.0, k = 1.380649e-23;
    for (int nm = 360; nm <= 830; nm++) {
        double lambda = nm * 1e-9;
        double radiance = (2.0 * h * c * c) / (pow(lambda, 5.0) * (exp((h * c) / (lambda * k * kelvin)) - 1.0));
        double w = nm;
        double xb = 1.056 * RevenantMDLCIEFit(w, 599.8, 37.9, 31.0) + 0.362 * RevenantMDLCIEFit(w, 442.0, 16.0, 26.7)
            - 0.065 * RevenantMDLCIEFit(w, 501.1, 20.4, 26.2);
        double yb = 0.821 * RevenantMDLCIEFit(w, 568.8, 46.9, 40.5) + 0.286 * RevenantMDLCIEFit(w, 530.9, 16.3, 31.1);
        double zb = 1.217 * RevenantMDLCIEFit(w, 437.0, 11.8, 36.0) + 0.681 * RevenantMDLCIEFit(w, 459.0, 26.0, 13.8);
        x += radiance * xb;
        y += radiance * yb;
        z += radiance * zb;
    }
    double r = 3.2406 * x - 1.5372 * y - 0.4986 * z;
    double g = -0.9689 * x + 1.8758 * y + 0.0415 * z;
    double b = 0.0557 * x - 0.2040 * y + 1.0570 * z;
    double peak = fmax(r, fmax(g, b));
    double channels[3] = {r / peak, g / peak, b / peak};
    for (int index = 0; index < 3; index++) {
        double value = channels[index] < 0.0 ? 0.0 : channels[index];
        rgb[index] = RevenantMDLGammaEncode((CGFloat)value);
    }
}

static CGFloat RevenantMDLFalloff(CGFloat distance, CGFloat start, CGFloat end)
{
    if (distance <= start) {
        return 1.0;
    }
    if (distance >= end || end <= start) {
        return 0.0;
    }
    CGFloat t = (distance - start) / (end - start);
    return (1.0 - t) * (1.0 - t);
}

static CGColorRef RevenantMDLScaledColor(CGColorRef source, CGColorSpaceRef colorSpace, CGFloat factor)
{
    CGFloat components[4] = {1.0, 1.0, 1.0, 1.0};
    size_t count = 4;
    if (source) {
        const CGFloat *values = CGColorGetComponents(source);
        size_t available = CGColorGetNumberOfComponents(source);
        if (available == 2) {
            components[0] = components[1] = components[2] = values[0];
            components[3] = values[1];
        } else if (available == 4) {
            for (size_t index = 0; index < 4; index++) {
                components[index] = values[index];
            }
        }
    }
    for (size_t index = 0; index < 3; index++) {
        components[index] *= factor;
    }
    return RevenantMDLColorCreate(colorSpace, components, count);
}

@implementation MDLLight {
    MDLLightType _lightType;
    NSString *_colorSpace;
}

- (instancetype)init
{
    self = [super init];
    if (self) {
        _colorSpace = @"kCGColorSpaceSRGB";
        if (!self.transform) {
            self.transform = [[MDLTransform alloc] init];
        }
    }
    return self;
}

- (MDLLightType)lightType
{
    return _lightType;
}

- (void)setLightType:(MDLLightType)lightType
{
    _lightType = lightType;
}

- (NSString *)colorSpace
{
    return _colorSpace;
}

- (void)setColorSpace:(NSString *)colorSpace
{
    _colorSpace = [colorSpace copy];
}

- (CGColorRef)irradianceAtPoint:(vector_float3)point
{
    return [self irradianceAtPoint:point colorSpace:RevenantMDLDeviceRGB()];
}

- (CGColorRef)irradianceAtPoint:(vector_float3)point colorSpace:(CGColorSpaceRef)colorSpace
{
    CGFloat gray[4] = {0.7, 0.7, 0.7, 1.0};
    return RevenantMDLOwnedColorUntilPoolDrains(RevenantMDLColorCreate(colorSpace, gray, 4));
}

@end

@implementation MDLPhysicallyPlausibleLight {
    CGColorRef _color;
    float _lumens;
    float _innerConeAngle;
    float _outerConeAngle;
    float _attenuationStartDistance;
    float _attenuationEndDistance;
}

- (instancetype)init
{
    self = [super init];
    if (self) {
        self.lightType = MDLLightTypeSpot;
        CGFloat defaults[4] = {1.0, 0.975, 0.98947, 1.0};
        _color = RevenantMDLColorCreate(NULL, defaults, 4);
        _lumens = 1000.0f;
        _innerConeAngle = 22.5f;
        _outerConeAngle = 45.0f;
        _attenuationStartDistance = 1.0f;
        _attenuationEndDistance = 200.0f;
    }
    return self;
}

- (void)dealloc
{
    CGColorRelease(_color);
}

- (CGColorRef)color
{
    return _color;
}

- (void)setColor:(CGColorRef)color
{
    CGColorRef retained = color ? CGColorRetain(color) : NULL;
    CGColorRelease(_color);
    _color = retained;
}

- (float)lumens
{
    return _lumens;
}

- (void)setLumens:(float)lumens
{
    _lumens = lumens;
}

- (float)innerConeAngle
{
    return _innerConeAngle;
}

- (void)setInnerConeAngle:(float)innerConeAngle
{
    _innerConeAngle = innerConeAngle;
}

- (float)outerConeAngle
{
    return _outerConeAngle;
}

- (void)setOuterConeAngle:(float)outerConeAngle
{
    _outerConeAngle = outerConeAngle;
}

- (float)attenuationStartDistance
{
    return _attenuationStartDistance;
}

- (void)setAttenuationStartDistance:(float)attenuationStartDistance
{
    _attenuationStartDistance = attenuationStartDistance;
}

- (float)attenuationEndDistance
{
    return _attenuationEndDistance;
}

- (void)setAttenuationEndDistance:(float)attenuationEndDistance
{
    _attenuationEndDistance = attenuationEndDistance;
}

- (void)setColorByTemperature:(float)temperature
{
    CGFloat rgb[3];
    RevenantMDLBlackbodyRGB((double)temperature, rgb);
    CGFloat components[4] = {rgb[0], rgb[1], rgb[2], 1.0};
    CGColorRef color = RevenantMDLColorCreate(NULL, components, 4);
    [self setColor:color];
    CGColorRelease(color);
}

- (CGColorRef)irradianceAtPoint:(vector_float3)point
{
    return [self irradianceAtPoint:point colorSpace:RevenantMDLDeviceRGB()];
}

- (CGColorRef)irradianceAtPoint:(vector_float3)point colorSpace:(CGColorSpaceRef)colorSpace
{
    matrix_float4x4 pose = self.transform.matrix;
    vector_float3 position = pose.columns[3].xyz;
    vector_float3 aim = -pose.columns[2].xyz;
    vector_float3 offset = point - position;
    float distanceValue = simd_length(offset);
    CGFloat distance = distanceValue;
    CGFloat factor = 0.0;
    switch (self.lightType) {
        case RevenantMDLLightKindAmbient:
        case RevenantMDLLightKindDirectional:
            factor = 1.0;
            break;
        case RevenantMDLLightKindPoint:
            factor = RevenantMDLFalloff(distance, _attenuationStartDistance, _attenuationEndDistance);
            break;
        case RevenantMDLLightKindSpot: {
            CGFloat angle = 0.0;
            if (distanceValue > 0.0f) {
                float cosine = simd_dot(aim, offset / distanceValue);
                cosine = cosine > 1.0f ? 1.0f : (cosine < -1.0f ? -1.0f : cosine);
                angle = acos((double)cosine) * 180.0 / M_PI;
            }
            CGFloat inner = _innerConeAngle, outer = _outerConeAngle;
            CGFloat cone = angle <= inner ? 1.0 : (angle >= outer || outer <= inner ? 0.0 : (outer - angle) / (outer - inner));
            factor = cone * RevenantMDLFalloff(distance, _attenuationStartDistance, _attenuationEndDistance);
            break;
        }
        default:
            factor = NAN;
            break;
    }
    return RevenantMDLOwnedColorUntilPoolDrains(RevenantMDLScaledColor(_color, colorSpace, factor));
}

@end
