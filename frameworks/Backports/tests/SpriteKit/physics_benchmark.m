#import <Foundation/Foundation.h>
#import <SpriteKit/SpriteKit.h>

double RevenantSKPhysicsBenchmark(NSUInteger bodies, NSUInteger frames);

int main(int argc, char *argv[])
{
    setlinebuf(stdout);
    @autoreleasepool {
        NSUInteger frames = 600;
        NSUInteger bodies[] = {10, 100};
        for (NSUInteger index = 0; index < sizeof(bodies) / sizeof(bodies[0]); index++) {
            double seconds = RevenantSKPhysicsBenchmark(bodies[index], frames);
            printf("PHYSICS_BENCH %lu dynamic bodies: %lu frames, mean %.1f us per frame, total %.3f s\n", (unsigned long)bodies[index], (unsigned long)frames, seconds / frames * 1e6, seconds);
        }
    }
    return 0;
}
