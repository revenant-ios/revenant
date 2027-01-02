#import <ModelIO/ModelIO.h>
#import <simd/simd.h>
#import <math.h>

#pragma clang diagnostic ignored "-Wobjc-missing-property-synthesis"

static const float RevenantMDLCameraDefaultSensorHeight = 24.0f;
static const float RevenantMDLCameraDefaultFieldOfView = 54.0f;
static const float RevenantMDLCameraFrameScale = 1.04999f;

static float RevenantMDLCameraHalfTangent(float sensorHeight, float focalLength)
{
    return sensorHeight / (2.0f * focalLength);
}

static float RevenantMDLCameraFocalForFieldOfView(float sensorHeight, float fieldOfView)
{
    return sensorHeight / (2.0f * tanf(fieldOfView * (float)M_PI / 360.0f));
}

static vector_float3 RevenantMDLCameraColumnsTimes(matrix_float4x4 basis, float x, float y, float z)
{
    return basis.columns[0].xyz * x + basis.columns[1].xyz * y + basis.columns[2].xyz * z;
}

static matrix_float4x4 RevenantMDLCameraLookMatrix(vector_float3 position, vector_float3 target)
{
    vector_float3 up = {0.0f, 1.0f, 0.0f};
    vector_float3 back = position - target;
    if (simd_length(back) == 0.0f) {
        back = (vector_float3){0.0f, 0.0f, 1.0f};
    }
    back = simd_normalize(back);
    vector_float3 right = simd_cross(up, back);
    if (simd_length(right) == 0.0f) {
        right = (vector_float3){1.0f, 0.0f, 0.0f};
    }
    right = simd_normalize(right);
    vector_float3 top = simd_cross(back, right);
    matrix_float4x4 result;
    result.columns[0] = (vector_float4){right.x, right.y, right.z, 0.0f};
    result.columns[1] = (vector_float4){top.x, top.y, top.z, 0.0f};
    result.columns[2] = (vector_float4){back.x, back.y, back.z, 0.0f};
    result.columns[3] = (vector_float4){position.x, position.y, position.z, 1.0f};
    return result;
}

static matrix_float4x4 RevenantMDLCameraTranslation(vector_float3 offset)
{
    matrix_float4x4 result = matrix_identity_float4x4;
    result.columns[3] = (vector_float4){offset.x, offset.y, offset.z, 1.0f};
    return result;
}

static matrix_float4x4 RevenantMDLCameraRigidInverse(matrix_float4x4 pose)
{
    vector_float3 x = pose.columns[0].xyz, y = pose.columns[1].xyz, z = pose.columns[2].xyz, p = pose.columns[3].xyz;
    matrix_float4x4 result;
    result.columns[0] = (vector_float4){x.x, y.x, z.x, 0.0f};
    result.columns[1] = (vector_float4){x.y, y.y, z.y, 0.0f};
    result.columns[2] = (vector_float4){x.z, y.z, z.z, 0.0f};
    vector_float3 q = (vector_float3){-simd_dot(x, p), -simd_dot(y, p), -simd_dot(z, p)};
    result.columns[3] = (vector_float4){q.x, q.y, q.z, 1.0f};
    return result;
}

@implementation MDLCamera {
    MDLCameraProjection _projection;
    float _nearVisibilityDistance;
    float _farVisibilityDistance;
    float _worldToMetersConversionScale;
    float _barrelDistortion;
    float _fisheyeDistortion;
    float _opticalVignetting;
    float _chromaticAberration;
    float _focalLength;
    float _focusDistance;
    float _fStop;
    NSUInteger _apertureBladeCount;
    float _maximumCircleOfConfusion;
    NSTimeInterval _shutterOpenInterval;
    float _sensorVerticalAperture;
    float _sensorAspect;
    vector_float2 _sensorEnlargement;
    vector_float2 _sensorShift;
    vector_float3 _flash;
    vector_float2 _exposureCompression;
    vector_float3 _exposure;
}

@synthesize projection = _projection;
@synthesize nearVisibilityDistance = _nearVisibilityDistance;
@synthesize farVisibilityDistance = _farVisibilityDistance;
@synthesize worldToMetersConversionScale = _worldToMetersConversionScale;
@synthesize barrelDistortion = _barrelDistortion;
@synthesize fisheyeDistortion = _fisheyeDistortion;
@synthesize opticalVignetting = _opticalVignetting;
@synthesize chromaticAberration = _chromaticAberration;
@synthesize focusDistance = _focusDistance;
@synthesize fStop = _fStop;
@synthesize apertureBladeCount = _apertureBladeCount;
@synthesize maximumCircleOfConfusion = _maximumCircleOfConfusion;
@synthesize shutterOpenInterval = _shutterOpenInterval;
@synthesize sensorVerticalAperture = _sensorVerticalAperture;
@synthesize sensorAspect = _sensorAspect;
@synthesize sensorEnlargement = _sensorEnlargement;
@synthesize sensorShift = _sensorShift;
@synthesize flash = _flash;
@synthesize exposureCompression = _exposureCompression;
@synthesize exposure = _exposure;

- (instancetype)init
{
    self = [super init];
    if (self) {
        _projection = MDLCameraProjectionPerspective;
        _nearVisibilityDistance = 0.1f;
        _farVisibilityDistance = 1000.0f;
        _worldToMetersConversionScale = 1.0f;
        _sensorVerticalAperture = RevenantMDLCameraDefaultSensorHeight;
        _sensorAspect = 1.5f;
        _focalLength = RevenantMDLCameraFocalForFieldOfView(RevenantMDLCameraDefaultSensorHeight, RevenantMDLCameraDefaultFieldOfView);
        _focusDistance = 2.5f;
        _fStop = 5.6f;
        _maximumCircleOfConfusion = 0.05f;
        _sensorEnlargement = (vector_float2){1.0f, 1.0f};
        _exposure = (vector_float3){1.0f, 1.0f, 1.0f};
        _exposureCompression = (vector_float2){1.0f, 1.0f};
        if (!self.transform) {
            self.transform = [[MDLTransform alloc] init];
        }
    }
    return self;
}

- (float)focalLength
{
    return _focalLength;
}

- (void)setFocalLength:(float)focalLength
{
    _focalLength = focalLength;
}

- (float)fieldOfView
{
    return 2.0f * atanf(RevenantMDLCameraHalfTangent(_sensorVerticalAperture, _focalLength)) * 180.0f / (float)M_PI;
}

- (void)setFieldOfView:(float)fieldOfView
{
    _focalLength = RevenantMDLCameraFocalForFieldOfView(_sensorVerticalAperture, fieldOfView);
}

- (vector_float3)revenant_position
{
    return self.transform.matrix.columns[3].xyz;
}

- (matrix_float4x4)projectionMatrix
{
    float tangent = RevenantMDLCameraHalfTangent(_sensorVerticalAperture, _focalLength);
    float near = _nearVisibilityDistance, far = _farVisibilityDistance;
    matrix_float4x4 result = {0};
    result.columns[0].x = 1.0f / (tangent * _sensorAspect);
    result.columns[1].y = 1.0f / tangent;
    result.columns[2].z = -(far + near) / (far - near);
    result.columns[2].w = -1.0f;
    result.columns[3].z = -2.0f * far * near / (far - near);
    return result;
}

- (void)lookAt:(vector_float3)focusPosition
{
    matrix_float4x4 pose = self.transform.matrix;
    self.transform.matrix = RevenantMDLCameraLookMatrix(pose.columns[3].xyz, focusPosition);
}

- (void)lookAt:(vector_float3)focusPosition from:(vector_float3)cameraPosition
{
    self.transform.matrix = RevenantMDLCameraLookMatrix(cameraPosition, focusPosition);
}

- (vector_float3)rayTo:(vector_int2)pixel forViewPort:(vector_int2)size
{
    float tangentY = RevenantMDLCameraHalfTangent(_sensorVerticalAperture, _focalLength);
    float tangentX = tangentY * _sensorAspect;
    float sx = 2.0f * (float)pixel.x / (float)size.x - 1.0f;
    float sy = 1.0f - 2.0f * (float)pixel.y / (float)size.y;
    vector_float3 direction = simd_normalize((vector_float3){sx * tangentX, sy * tangentY, -1.0f});
    return RevenantMDLCameraColumnsTimes(self.transform.matrix, direction.x, direction.y, direction.z);
}

- (void)frameBoundingBox:(MDLAxisAlignedBoundingBox)boundingBox setNearAndFar:(BOOL)setNearAndFar
{
    vector_float3 centre = (boundingBox.minBounds + boundingBox.maxBounds) * 0.5f;
    vector_float3 half = (boundingBox.maxBounds - boundingBox.minBounds) * 0.5f;
    float radius = simd_length(half);
    vector_float3 position = [self revenant_position];
    vector_float3 offset = position - centre;
    if (simd_length(offset) == 0.0f) {
        offset = (vector_float3){0.0f, 0.0f, 1.0f};
    }
    float halfVertical = RevenantMDLCameraHalfTangent(_sensorVerticalAperture, _focalLength);
    float halfAngle = atanf(halfVertical);
    float distance = radius * RevenantMDLCameraFrameScale / sinf(halfAngle);
    vector_float3 framed = position + simd_normalize(offset) * distance;
    self.transform.matrix = RevenantMDLCameraLookMatrix(framed, centre);
    if (setNearAndFar) {
        float along = simd_length(framed - centre);
        float near = along - radius;
        _nearVisibilityDistance = near > 0.0f ? near : 0.0001f;
        _farVisibilityDistance = along + radius;
    }
}

- (MDLTexture *)bokehKernelWithSize:(vector_int2)size
{
    NSInteger width = size.x, height = size.y;
    if (width <= 0 || height <= 0) {
        return nil;
    }
    NSMutableData *pixels = [NSMutableData dataWithLength:(NSUInteger)(width * height * 4)];
    uint8_t *bytes = pixels.mutableBytes;
    double radius = (double)(width / 2);
    double centreX = (double)(width / 2) + 0.5, centreY = (double)(height / 2) + 0.5;
    NSUInteger blades = self.apertureBladeCount;
    double vertexX[blades > 2 ? blades : 1], vertexY[blades > 2 ? blades : 1];
    if (blades > 2) {
        for (NSUInteger index = 0; index < blades; index++) {
            double angle = 2.0 * M_PI * (double)index / (double)blades;
            vertexX[index] = centreX + radius * cos(angle);
            vertexY[index] = centreY + radius * sin(angle);
        }
    }
    for (NSInteger y = 0; y < height; y++) {
        for (NSInteger x = 0; x < width; x++) {
            double px = (double)x + 0.5, py = (double)y + 0.5;
            BOOL inside = YES;
            if (blades <= 2) {
                double dx = px - centreX, dy = py - centreY;
                inside = dx * dx + dy * dy < radius * radius;
            } else {
                for (NSUInteger index = 0; index < blades && inside; index++) {
                    NSUInteger next = (index + 1) % blades;
                    double midX = (vertexX[index] + vertexX[next]) / 2.0, midY = (vertexY[index] + vertexY[next]) / 2.0;
                    double normalX = midX - centreX, normalY = midY - centreY;
                    if ((px - midX) * normalX + (py - midY) * normalY >= 0.0) {
                        inside = NO;
                    }
                }
            }
            uint8_t value = inside ? 255 : 0;
            uint8_t *pixel = bytes + (y * width + x) * 4;
            pixel[0] = pixel[1] = pixel[2] = value;
            pixel[3] = 255;
        }
    }
    return [[MDLTexture alloc] initWithData:pixels topLeftOrigin:YES name:@"bokeh" dimensions:size rowStride:width * 4
                               channelCount:4 channelEncoding:MDLTextureChannelEncodingUInt8 isCube:NO];
}

- (id)copyWithZone:(NSZone *)zone
{
    MDLCamera *copy = [[[self class] allocWithZone:zone] init];
    copy.transform = [[MDLTransform alloc] initWithMatrix:self.transform.matrix];
    copy.projection = _projection;
    copy.nearVisibilityDistance = _nearVisibilityDistance;
    copy.farVisibilityDistance = _farVisibilityDistance;
    copy.worldToMetersConversionScale = _worldToMetersConversionScale;
    copy.barrelDistortion = _barrelDistortion;
    copy.fisheyeDistortion = _fisheyeDistortion;
    copy.opticalVignetting = _opticalVignetting;
    copy.chromaticAberration = _chromaticAberration;
    copy.focalLength = _focalLength;
    copy.focusDistance = _focusDistance;
    copy.fStop = _fStop;
    copy.apertureBladeCount = _apertureBladeCount;
    copy.maximumCircleOfConfusion = _maximumCircleOfConfusion;
    copy.shutterOpenInterval = _shutterOpenInterval;
    copy.sensorVerticalAperture = _sensorVerticalAperture;
    copy.sensorAspect = _sensorAspect;
    copy.sensorEnlargement = _sensorEnlargement;
    copy.sensorShift = _sensorShift;
    copy.flash = _flash;
    copy.exposureCompression = _exposureCompression;
    copy.exposure = _exposure;
    return copy;
}

@end

@implementation MDLStereoscopicCamera {
    float _interPupillaryDistance;
    float _leftVergence;
    float _rightVergence;
    float _overlap;
}

@synthesize interPupillaryDistance = _interPupillaryDistance;
@synthesize leftVergence = _leftVergence;
@synthesize rightVergence = _rightVergence;
@synthesize overlap = _overlap;

- (instancetype)init
{
    self = [super init];
    if (self) {
        _interPupillaryDistance = 63.0f;
    }
    return self;
}

- (float)revenant_eyeOffset
{
    return _interPupillaryDistance * 0.01f / self.worldToMetersConversionScale;
}

- (matrix_float4x4)leftViewMatrix
{
    matrix_float4x4 pose = self.transform.matrix;
    return simd_mul(RevenantMDLCameraTranslation((vector_float3){-[self revenant_eyeOffset], 0.0f, 0.0f}), RevenantMDLCameraRigidInverse(pose));
}

- (matrix_float4x4)rightViewMatrix
{
    matrix_float4x4 pose = self.transform.matrix;
    return simd_mul(RevenantMDLCameraTranslation((vector_float3){[self revenant_eyeOffset], 0.0f, 0.0f}), RevenantMDLCameraRigidInverse(pose));
}

- (matrix_float4x4)leftProjectionMatrix
{
    return self.projectionMatrix;
}

- (matrix_float4x4)rightProjectionMatrix
{
    return self.projectionMatrix;
}

@end
