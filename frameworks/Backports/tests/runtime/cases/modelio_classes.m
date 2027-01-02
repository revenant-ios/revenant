#import "../app/revenant_check.h"
#import <ModelIO/ModelIO.h>
#import <CoreGraphics/CoreGraphics.h>

REVENANT_CASE(modelio_classes)
{
    MDLCamera *camera = [[MDLCamera alloc] init];
    [camera lookAt:(vector_float3){0, 0, 0} from:(vector_float3){3, 4, 5}];
    matrix_float4x4 pose = camera.transform.matrix;
    vector_float3 back = pose.columns[2].xyz;
    BOOL placed = fabsf(pose.columns[3].x - 3.0f) < 1e-4f && fabsf(pose.columns[3].z - 5.0f) < 1e-4f
        && fabsf(back.x - 0.4243f) < 1e-3f && fabsf(back.z - 0.7071f) < 1e-3f;
    revenant_expect_true(@"a camera looks from its position at its target, with its back axis towards the position", placed != (BOOL)negative,
                         [NSString stringWithFormat:@"position (%.4f, %.4f, %.4f), back (%.4f, %.4f, %.4f)", pose.columns[3].x, pose.columns[3].y, pose.columns[3].z, back.x, back.y, back.z]);

    vector_float3 centre = [camera rayTo:(vector_int2){50, 25} forViewPort:(vector_int2){100, 50}];
    BOOL through = fabsf(centre.x + back.x) < 1e-3f && fabsf(centre.y + back.y) < 1e-3f && fabsf(centre.z + back.z) < 1e-3f;
    revenant_expect_true(@"the ray through the centre pixel points along the view axis", through != (BOOL)negative,
                         [NSString stringWithFormat:@"ray (%.4f, %.4f, %.4f)", centre.x, centre.y, centre.z]);

    matrix_float4x4 projection = camera.projectionMatrix;
    float tangent = 1.0f / projection.columns[1].y;
    revenant_expect_true(@"the default perspective matches a 54 degree vertical field of view", (fabsf(tangent - tan(27.0 * M_PI / 180.0)) < 1e-3f) != (BOOL)negative,
                         [NSString stringWithFormat:@"m11 %.4f", projection.columns[1].y]);

    MDLStereoscopicCamera *stereo = [[MDLStereoscopicCamera alloc] init];
    matrix_float4x4 left = stereo.leftViewMatrix;
    revenant_expect_true(@"the left eye view is offset by half the default IPD in centimetres", (fabsf(left.columns[3].x + 0.63f) < 1e-4f) != (BOOL)negative,
                         [NSString stringWithFormat:@"translation x %.4f", left.columns[3].x]);

    MDLPhysicallyPlausibleLight *light = [[MDLPhysicallyPlausibleLight alloc] init];
    light.lightType = MDLLightTypePoint;
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGFloat components[4] = {1.0, 0.5, 0.3, 1.0};
    CGColorRef colour = CGColorCreate(space, components);
    light.color = colour;
    light.attenuationStartDistance = 0;
    light.attenuationEndDistance = 10;
    const CGFloat *irradiance = CGColorGetComponents([light irradianceAtPoint:(vector_float3){1, 0, 0}]);
    revenant_expect_true(@"a point light falls off as the square of the remaining range", (fabs(irradiance[0] - 0.81) < 1e-3) != (BOOL)negative,
                         [NSString stringWithFormat:@"red %.4f", irradiance[0]]);
    CGColorRelease(colour);
    CGColorSpaceRelease(space);
}
