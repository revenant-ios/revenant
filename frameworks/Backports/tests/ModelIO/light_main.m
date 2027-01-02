#import <Foundation/Foundation.h>
#import <ModelIO/ModelIO.h>
#import <CoreGraphics/CoreGraphics.h>

static void print_color(const char *label, CGColorRef color)
{
    const CGFloat *v = CGColorGetComponents(color);
    size_t count = CGColorGetNumberOfComponents(color);
    printf("%s", label);
    for (size_t index = 0; index < count; index++) {
        printf(" %.3f", v[index]);
    }
    printf("\n");
}

static CGColorRef make_color(CGFloat r, CGFloat g, CGFloat b)
{
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGFloat components[4] = {r, g, b, 1.0};
    CGColorRef color = CGColorCreate(space, components);
    CGColorSpaceRelease(space);
    return color;
}

int main(void)
{
    @autoreleasepool {
        MDLLight *plain = [[MDLLight alloc] init];
        printf("base type %lu colorSpace %s\n", (unsigned long)plain.lightType, plain.colorSpace.UTF8String);
        print_color("base irradiance", [plain irradianceAtPoint:(vector_float3){0, 0, 0}]);
        plain.lightType = MDLLightTypeDirectional;
        print_color("base directional irradiance", [plain irradianceAtPoint:(vector_float3){2, 0, 0}]);

        MDLPhysicallyPlausibleLight *defaults = [[MDLPhysicallyPlausibleLight alloc] init];
        printf("defaults type %lu lumens %.1f inner %.1f outer %.1f start %.1f end %.1f colorSpace %s\n",
               (unsigned long)defaults.lightType, defaults.lumens, defaults.innerConeAngle, defaults.outerConeAngle,
               defaults.attenuationStartDistance, defaults.attenuationEndDistance, defaults.colorSpace.UTF8String);
        print_color("defaults colour", defaults.color);

        CGColorRef red = make_color(1.0, 0.5, 0.3);
        MDLPhysicallyPlausibleLight *point = [[MDLPhysicallyPlausibleLight alloc] init];
        point.lightType = MDLLightTypePoint;
        point.color = red;
        point.attenuationStartDistance = 0;
        point.attenuationEndDistance = 10;
        point.lumens = 1000;
        vector_float3 points[] = {{0, 0, 0}, {1, 0, 0}, {2, 0, 0}, {5, 0, 0}, {0, 3, 4}, {10.5f, 0, 0}};
        for (int index = 0; index < 6; index++) {
            char label[80];
            snprintf(label, sizeof label, "point (%g %g %g)", points[index].x, points[index].y, points[index].z);
            print_color(label, [point irradianceAtPoint:points[index]]);
        }
        point.lumens = 10;
        print_color("point lumens 10 at 1", [point irradianceAtPoint:(vector_float3){1, 0, 0}]);
        point.lumens = 1000;
        point.attenuationStartDistance = 2;
        vector_float3 ramp[] = {{1, 0, 0}, {3, 0, 0}, {6, 0, 0}, {10, 0, 0}, {12, 0, 0}};
        for (int index = 0; index < 5; index++) {
            char label[80];
            snprintf(label, sizeof label, "start 2 at %g", ramp[index].x);
            print_color(label, [point irradianceAtPoint:ramp[index]]);
        }

        MDLPhysicallyPlausibleLight *directional = [[MDLPhysicallyPlausibleLight alloc] init];
        directional.lightType = MDLLightTypeDirectional;
        directional.color = red;
        print_color("directional at 5", [directional irradianceAtPoint:(vector_float3){5, 0, 0}]);
        MDLPhysicallyPlausibleLight *ambient = [[MDLPhysicallyPlausibleLight alloc] init];
        ambient.lightType = MDLLightTypeAmbient;
        ambient.color = red;
        print_color("ambient anywhere", [ambient irradianceAtPoint:(vector_float3){3, 3, 3}]);

        MDLPhysicallyPlausibleLight *spot = [[MDLPhysicallyPlausibleLight alloc] init];
        spot.lightType = MDLLightTypeSpot;
        spot.color = red;
        spot.attenuationStartDistance = 0;
        spot.attenuationEndDistance = 100;
        spot.innerConeAngle = 20;
        spot.outerConeAngle = 40;
        for (int degrees = 0; degrees <= 60; degrees += 5) {
            float radians = degrees * (float)M_PI / 180.0f;
            vector_float3 p = (vector_float3){3 * sinf(radians), 0, -3 * cosf(radians)};
            char label[80];
            snprintf(label, sizeof label, "spot %d degrees", degrees);
            print_color(label, [spot irradianceAtPoint:p]);
        }
        print_color("spot behind", [spot irradianceAtPoint:(vector_float3){0, 0, 2}]);
        spot.attenuationEndDistance = 10;
        print_color("spot end 10 on axis at 2", [spot irradianceAtPoint:(vector_float3){0, 0, -2}]);

        MDLPhysicallyPlausibleLight *cool = [[MDLPhysicallyPlausibleLight alloc] init];
        cool.lightType = MDLLightTypePoint;
        [cool setColorByTemperature:6500];
        print_color("temperature 6500", cool.color);
        [cool setColorByTemperature:2700];
        print_color("temperature 2700", cool.color);
        [cool setColorByTemperature:1000];
        print_color("temperature 1000", cool.color);
        CGColorRelease(red);
    }
    return 0;
}
