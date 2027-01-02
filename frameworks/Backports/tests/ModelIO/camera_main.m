#import <Foundation/Foundation.h>
#import <ModelIO/ModelIO.h>

static float tiny(float value)
{
    return fabsf(value) < 0.0005f ? 0.0f : value;
}

static MDLAxisAlignedBoundingBox make_box(vector_float3 low, vector_float3 high)
{
    MDLAxisAlignedBoundingBox box;
    box.minBounds = low;
    box.maxBounds = high;
    return box;
}

static void print_matrix(const char *label, matrix_float4x4 m)
{
    printf("%s", label);
    for (int column = 0; column < 4; column++) {
        printf(" [%.3f %.3f %.3f %.3f]", tiny(m.columns[column].x), tiny(m.columns[column].y), tiny(m.columns[column].z), tiny(m.columns[column].w));
    }
    printf("\n");
}

static void print_vector(const char *label, vector_float3 v)
{
    printf("%s (%.4f %.4f %.4f)\n", label, v.x, v.y, v.z);
}

static void print_box(MDLCamera *camera, const char *label, MDLAxisAlignedBoundingBox box, BOOL setNearAndFar)
{
    [camera frameBoundingBox:box setNearAndFar:setNearAndFar];
    matrix_float4x4 m = camera.transform.matrix;
    printf("%s position (%.2f %.2f %.2f) right (%.2f %.2f %.2f) back (%.2f %.2f %.2f)\n", label,
           m.columns[3].x, m.columns[3].y, m.columns[3].z, m.columns[0].x, m.columns[0].y, m.columns[0].z,
           m.columns[2].x, m.columns[2].y, m.columns[2].z);
}

int main(void)
{
    @autoreleasepool {
        MDLCamera *camera = [[MDLCamera alloc] init];
        printf("defaults projection %ld near %.4f far %.4f scale %.4f\n", (long)camera.projection, camera.nearVisibilityDistance, camera.farVisibilityDistance, camera.worldToMetersConversionScale);
        printf("defaults barrel %.4f fisheye %.4f vignetting %.4f chromatic %.4f\n", camera.barrelDistortion, camera.fisheyeDistortion, camera.opticalVignetting, camera.chromaticAberration);
        printf("defaults focal %.4f fov %.4f focus %.4f fstop %.4f blades %lu coc %.4f shutter %.4f\n", camera.focalLength, camera.fieldOfView, camera.focusDistance, camera.fStop, (unsigned long)camera.apertureBladeCount, camera.maximumCircleOfConfusion, camera.shutterOpenInterval);
        printf("defaults sensor %.4f aspect %.4f enlargement (%.4f %.4f) shift (%.4f %.4f)\n", camera.sensorVerticalAperture, camera.sensorAspect, camera.sensorEnlargement.x, camera.sensorEnlargement.y, camera.sensorShift.x, camera.sensorShift.y);
        print_vector("defaults flash", camera.flash);
        print_vector("defaults exposure", camera.exposure);
        printf("defaults exposure compression (%.4f %.4f)\n", camera.exposureCompression.x, camera.exposureCompression.y);
        print_matrix("defaults projection", camera.projectionMatrix);
        print_matrix("defaults transform", camera.transform.matrix);

        camera.fieldOfView = 90;
        printf("fov 90 gives focal %.4f fov %.4f\n", camera.focalLength, camera.fieldOfView);
        camera.focalLength = 35;
        printf("focal 35 gives fov %.4f\n", camera.fieldOfView);
        camera.sensorVerticalAperture = 12;
        printf("sensor 12 keeps focal %.4f and gives fov %.4f\n", camera.focalLength, camera.fieldOfView);
        camera.fieldOfView = 60;
        printf("fov 60 gives focal %.4f sensor %.4f\n", camera.focalLength, camera.sensorVerticalAperture);
        camera.sensorVerticalAperture = 24;
        camera.fieldOfView = 54;

        camera.projection = MDLCameraProjectionOrthographic;
        print_matrix("orthographic projection", camera.projectionMatrix);
        camera.projection = MDLCameraProjectionPerspective;
        camera.nearVisibilityDistance = 1;
        camera.farVisibilityDistance = 100;
        print_matrix("perspective 1 to 100", camera.projectionMatrix);
        camera.nearVisibilityDistance = 0.1f;
        camera.farVisibilityDistance = 1000;
        camera.sensorAspect = 1.0f;
        print_matrix("aspect 1 projection", camera.projectionMatrix);
        camera.sensorAspect = 1.5f;

        MDLCamera *aim = [[MDLCamera alloc] init];
        [aim lookAt:(vector_float3){0, 0, 0} from:(vector_float3){0, 0, 5}];
        print_matrix("look from 0 0 5 at origin", aim.transform.matrix);
        [aim lookAt:(vector_float3){1, 0, 0}];
        print_matrix("look at 1 0 0 keeping position", aim.transform.matrix);
        MDLCamera *third = [[MDLCamera alloc] init];
        [third lookAt:(vector_float3){0, 0, 0} from:(vector_float3){3, 4, 5}];
        print_matrix("look from 3 4 5 at origin", third.transform.matrix);
        print_vector("ray centre", [third rayTo:(vector_int2){50, 25} forViewPort:(vector_int2){100, 50}]);
        print_vector("ray top left", [third rayTo:(vector_int2){0, 0} forViewPort:(vector_int2){100, 50}]);
        print_vector("ray bottom right", [third rayTo:(vector_int2){99, 49} forViewPort:(vector_int2){100, 50}]);

        MDLCamera *framed = [[MDLCamera alloc] init];
        MDLAxisAlignedBoundingBox box = make_box((vector_float3){-1, -1, -11}, (vector_float3){1, 1, -9});
        print_box(framed, "frame centred transform", box, NO);
        MDLCamera *off = [[MDLCamera alloc] init];
        MDLAxisAlignedBoundingBox offBox = make_box((vector_float3){4, -1, -11}, (vector_float3){6, 1, -9});
        print_box(off, "frame off-axis transform", offBox, NO);
        MDLCamera *sized = [[MDLCamera alloc] init];
        MDLAxisAlignedBoundingBox big = make_box((vector_float3){-2, -2, -12}, (vector_float3){2, 2, -8});
        print_box(sized, "frame double transform", big, NO);
        MDLCamera *wide = [[MDLCamera alloc] init];
        wide.fieldOfView = 90;
        print_box(wide, "frame fov 90 transform", box, NO);
        MDLCamera *ranged = [[MDLCamera alloc] init];
        [ranged frameBoundingBox:box setNearAndFar:YES];
        printf("frame near and far set %d\n", ranged.nearVisibilityDistance > 0.0f && ranged.farVisibilityDistance > ranged.nearVisibilityDistance);

        MDLStereoscopicCamera *stereo = [[MDLStereoscopicCamera alloc] init];
        printf("stereo defaults ipd %.4f left vergence %.4f right vergence %.4f overlap %.4f\n", stereo.interPupillaryDistance, stereo.leftVergence, stereo.rightVergence, stereo.overlap);
        print_matrix("stereo left view", stereo.leftViewMatrix);
        print_matrix("stereo right view", stereo.rightViewMatrix);
        print_matrix("stereo left projection", stereo.leftProjectionMatrix);
        print_matrix("stereo right projection", stereo.rightProjectionMatrix);
        stereo.worldToMetersConversionScale = 0.001f;
        stereo.interPupillaryDistance = 63;
        print_matrix("stereo scale 0.001 left view", stereo.leftViewMatrix);
        stereo.worldToMetersConversionScale = 1.0f;
        stereo.interPupillaryDistance = 100;
        print_matrix("stereo ipd 100 left view", stereo.leftViewMatrix);
        stereo.leftVergence = 0.2f;
        stereo.rightVergence = -0.2f;
        print_matrix("stereo vergence left view", stereo.leftViewMatrix);
        print_matrix("stereo vergence right view", stereo.rightViewMatrix);
        stereo.leftVergence = 0;
        stereo.rightVergence = 0;
        stereo.overlap = 0.5f;
        print_matrix("stereo overlap left projection", stereo.leftProjectionMatrix);
        stereo.overlap = 0;
        stereo.sensorShift = (vector_float2){0.5f, 0};
        print_matrix("stereo shift left projection", stereo.leftProjectionMatrix);
        printf("stereo supers %d\n", [stereo isKindOfClass:[MDLCamera class]]);

        NSInteger blades[] = {0, 3, 4, 5, 6, 8};
        for (int index = 0; index < 6; index++) {
            for (int size = 0; size < 2; size++) {
                int edge = size == 0 ? 64 : 33;
                MDLCamera *kernel = [[MDLCamera alloc] init];
                kernel.apertureBladeCount = (NSUInteger)blades[index];
                MDLTexture *texture = [kernel bokehKernelWithSize:(vector_int2){edge, edge}];
                NSData *texels = [texture texelDataWithTopLeftOrigin];
                const uint8_t *bytes = texels.bytes;
                unsigned long inside = 0, checksum = 0, alpha = 0;
                for (int pixel = 0; pixel < edge * edge; pixel++) {
                    if (bytes[pixel * 4] == 255) {
                        inside++;
                        checksum += (unsigned long)pixel;
                    }
                    alpha += bytes[pixel * 4 + 3];
                }
                printf("bokeh blades %ld size %d inside %lu checksum %lu alpha %lu channels %ld bytes %lu\n", (long)blades[index], edge, inside, checksum, alpha / (unsigned long)(edge * edge), (long)texture.dimensions.x, (unsigned long)texels.length);
            }
        }
    }
    return 0;
}
