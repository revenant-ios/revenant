#import "../app/revenant_check.h"
#import <UIKit/UIKit.h>
#include <math.h>
#include <stdlib.h>
#import <HealthKit/HealthKit.h>
#import <HealthKitUI/HealthKitUI.h>

#pragma clang diagnostic ignored "-Wdeprecated-declarations"
#pragma clang diagnostic ignored "-Wunguarded-availability-new"

#define RevenantRingSide 200

static void revenant_ring_pump(NSTimeInterval seconds)
{
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while ([deadline timeIntervalSinceNow] > 0)
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
}

static unsigned char *revenant_ring_render(HKActivityRingView *ring)
{
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(RevenantRingSide, RevenantRingSide), NO, 1);
    [ring drawRect:CGRectMake(0, 0, RevenantRingSide, RevenantRingSide)];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    unsigned char *pixels = calloc(RevenantRingSide * RevenantRingSide * 4, 1);
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef bitmap = CGBitmapContextCreate(pixels, RevenantRingSide, RevenantRingSide, 8, RevenantRingSide * 4, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGContextDrawImage(bitmap, CGRectMake(0, 0, RevenantRingSide, RevenantRingSide), image.CGImage);
    CGContextRelease(bitmap);
    CGColorSpaceRelease(space);
    return pixels;
}

static const unsigned char *revenant_ring_at(const unsigned char *pixels, double angle, double radius)
{
    double x = RevenantRingSide / 2 + radius * cos(angle);
    double y = RevenantRingSide / 2 + radius * sin(angle);
    return pixels + ((NSInteger)y * RevenantRingSide + (NSInteger)x) * 4;
}

static BOOL revenant_ring_is(const unsigned char *p, int r0, int r1, int g0, int g1, int b0, int b1, int a0, int a1)
{
    return p[0] >= r0 && p[0] <= r1 && p[1] >= g0 && p[1] <= g1 && p[2] >= b0 && p[2] <= b1 && p[3] >= a0 && p[3] <= a1;
}

static HKQuantity *revenant_ring_quantity(HKUnit *unit, double value)
{
    return [HKQuantity quantityWithUnit:unit doubleValue:value];
}

static HKActivitySummary *revenant_ring_summary(double energy, double energyGoal, double exercise, double exerciseGoal, double stand, double standGoal)
{
    HKActivitySummary *summary = [[HKActivitySummary alloc] init];
    summary.activeEnergyBurned = revenant_ring_quantity([HKUnit kilocalorieUnit], energy);
    summary.activeEnergyBurnedGoal = revenant_ring_quantity([HKUnit kilocalorieUnit], energyGoal);
    summary.appleExerciseTime = revenant_ring_quantity([HKUnit minuteUnit], exercise);
    summary.appleExerciseTimeGoal = revenant_ring_quantity([HKUnit minuteUnit], exerciseGoal);
    summary.appleStandHours = revenant_ring_quantity([HKUnit countUnit], stand);
    summary.appleStandHoursGoal = revenant_ring_quantity([HKUnit countUnit], standGoal);
    return summary;
}

REVENANT_CASE(healthkit_activity_ring)
{
    Class ringClass = NSClassFromString(@"HKActivityRingView");
    revenant_expect_true(@"HKActivityRingView resolves to the backport", ringClass != nil && [ringClass isSubclassOfClass:[UIView class]] != (BOOL)negative,
                         NSStringFromClass(ringClass) ?: @"no class");
    if (!ringClass)
        return;
    HKActivityRingView *ring = [[HKActivityRingView alloc] initWithFrame:CGRectMake(0, 0, RevenantRingSide, RevenantRingSide)];
    HKActivitySummary *summary = revenant_ring_summary(300, 400, 45, 30, 6, 12);
    [ring setActivitySummary:summary animated:NO];
    revenant_expect_true(@"the view keeps the summary it displays", (ring.activitySummary == summary) != (BOOL)negative, @"the summary differs");

    unsigned char *pixels = revenant_ring_render(ring);
    const unsigned char *moveLit = revenant_ring_at(pixels, 0, 90);
    const unsigned char *moveTrack = revenant_ring_at(pixels, -2.1, 90);
    const unsigned char *exerciseOver = revenant_ring_at(pixels, 0, 60);
    const unsigned char *exerciseLit = revenant_ring_at(pixels, -2.36, 60);
    const unsigned char *standLit = revenant_ring_at(pixels, 0, 30);
    const unsigned char *standTrack = revenant_ring_at(pixels, -2.36, 30);

    revenant_expect_true(@"the move ring is lit inside its sweep", revenant_ring_is(moveLit, 200, 255, 0, 60, 0, 130, 250, 255) != (BOOL)negative,
                         [NSString stringWithFormat:@"%d %d %d %d", moveLit[0], moveLit[1], moveLit[2], moveLit[3]]);
    revenant_expect_true(@"the move ring is a faint track outside its sweep", revenant_ring_is(moveTrack, 0, 80, 0, 30, 0, 50, 30, 80) != (BOOL)negative,
                         [NSString stringWithFormat:@"%d %d %d %d", moveTrack[0], moveTrack[1], moveTrack[2], moveTrack[3]]);
    revenant_expect_true(@"an exercise ring past its goal draws the overflow lap darker",
                         revenant_ring_is(exerciseOver, 80, 130, 130, 190, 10, 60, 250, 255) != (BOOL)negative,
                         [NSString stringWithFormat:@"%d %d %d %d", exerciseOver[0], exerciseOver[1], exerciseOver[2], exerciseOver[3]]);
    revenant_expect_true(@"the first lap of an exercise ring past its goal is bright",
                         revenant_ring_is(exerciseLit, 0, 200, 200, 255, 0, 120, 250, 255) != (BOOL)negative,
                         [NSString stringWithFormat:@"%d %d %d %d", exerciseLit[0], exerciseLit[1], exerciseLit[2], exerciseLit[3]]);
    revenant_expect_true(@"the stand ring is lit to half its goal", revenant_ring_is(standLit, 0, 30, 180, 255, 230, 255, 250, 255) != (BOOL)negative,
                         [NSString stringWithFormat:@"%d %d %d %d", standLit[0], standLit[1], standLit[2], standLit[3]]);
    revenant_expect_true(@"the stand ring is a track past half its goal", revenant_ring_is(standTrack, 0, 10, 10, 80, 30, 80, 30, 80) != (BOOL)negative,
                         [NSString stringWithFormat:@"%d %d %d %d", standTrack[0], standTrack[1], standTrack[2], standTrack[3]]);
    free(pixels);

    HKActivityRingView *animated = [[HKActivityRingView alloc] initWithFrame:CGRectMake(0, 0, RevenantRingSide, RevenantRingSide)];
    [animated setActivitySummary:nil animated:NO];
    [animated setActivitySummary:summary animated:YES];
    unsigned char *atStart = revenant_ring_render(animated);
    BOOL startsEmpty = !revenant_ring_is(revenant_ring_at(atStart, 0, 90), 200, 255, 0, 60, 0, 130, 250, 255);
    free(atStart);
    revenant_ring_pump(1.5);
    unsigned char *after = revenant_ring_render(animated);
    BOOL endsFull = revenant_ring_is(revenant_ring_at(after, 0, 90), 200, 255, 0, 60, 0, 130, 250, 255);
    free(after);
    revenant_expect_true(@"an animated change starts from the previous ring", startsEmpty != (BOOL)negative, @"the ring was already drawn");
    revenant_expect_true(@"an animated change ends at the new summary", endsFull != (BOOL)negative, @"the ring did not reach the summary");
}
