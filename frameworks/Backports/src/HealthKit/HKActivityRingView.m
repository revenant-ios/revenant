#import <HealthKit/HealthKit.h>
#import <HealthKitUI/HKActivityRingView.h>
#import <UIKit/UIKit.h>

#pragma clang diagnostic ignored "-Wdeprecated-declarations"
#pragma clang diagnostic ignored "-Wunguarded-availability-new"
#pragma clang diagnostic ignored "-Wobjc-missing-property-synthesis"

#define RevenantActivityRings 3
static const NSTimeInterval RevenantActivityRingAnimation = 0.5;

static double revenant_ring_fraction(HKQuantity *value, HKQuantity *goal, HKUnit *unit)
{
    if (!value || !goal)
        return 0;
    double target = [goal doubleValueForUnit:unit];
    return target > 0 ? [value doubleValueForUnit:unit] / target : 0;
}

static void revenant_ring_fractions(HKActivitySummary *summary, double fractions[RevenantActivityRings])
{
    fractions[0] = revenant_ring_fraction(summary.activeEnergyBurned, summary.activeEnergyBurnedGoal, [HKUnit kilocalorieUnit]);
    HKQuantity *exerciseGoal = summary.exerciseTimeGoal ?: summary.appleExerciseTimeGoal;
    fractions[1] = revenant_ring_fraction(summary.appleExerciseTime, exerciseGoal, [HKUnit minuteUnit]);
    fractions[2] = revenant_ring_fraction(summary.appleStandHours, summary.appleStandHoursGoal, [HKUnit countUnit]);
}

static UIColor *revenant_ring_color(NSUInteger ring, CGFloat shade)
{
    static const CGFloat colors[RevenantActivityRings][3] = {
        {250.0 / 255.0, 17.0 / 255.0, 79.0 / 255.0},
        {146.0 / 255.0, 232.0 / 255.0, 42.0 / 255.0},
        {0, 199.0 / 255.0, 1},
    };
    return [UIColor colorWithRed:colors[ring][0] * shade green:colors[ring][1] * shade blue:colors[ring][2] * shade alpha:1];
}

@implementation HKActivityRingView {
    HKActivitySummary *_activitySummary;
    double _shown[RevenantActivityRings];
    double _from[RevenantActivityRings];
    double _to[RevenantActivityRings];
    NSTimer *_timer;
    NSTimeInterval _started;
}

- (instancetype)initWithFrame:(CGRect)frame
{
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;
    }
    return self;
}

- (void)dealloc
{
    [_timer invalidate];
}

- (HKActivitySummary *)activitySummary
{
    return _activitySummary;
}

- (void)setActivitySummary:(HKActivitySummary *)activitySummary
{
    [self setActivitySummary:activitySummary animated:NO];
}

- (void)setActivitySummary:(HKActivitySummary *)activitySummary animated:(BOOL)animated
{
    _activitySummary = activitySummary;
    double targets[RevenantActivityRings] = {0, 0, 0};
    if (activitySummary)
        revenant_ring_fractions(activitySummary, targets);
    for (NSUInteger ring = 0; ring < RevenantActivityRings; ring++) {
        _from[ring] = _shown[ring];
        _to[ring] = targets[ring];
    }
    [_timer invalidate];
    _timer = nil;
    if (!animated || !activitySummary) {
        for (NSUInteger ring = 0; ring < RevenantActivityRings; ring++)
            _shown[ring] = _to[ring];
        [self setNeedsDisplay];
        return;
    }
    _started = [NSDate timeIntervalSinceReferenceDate];
    _timer = [NSTimer scheduledTimerWithTimeInterval:1.0 / 60.0 target:self selector:@selector(revenant_step:) userInfo:nil repeats:YES];
    [self revenant_step:nil];
}

- (void)revenant_step:(NSTimer *)timer
{
    NSTimeInterval progress = ([NSDate timeIntervalSinceReferenceDate] - _started) / RevenantActivityRingAnimation;
    BOOL finished = progress >= 1;
    double eased = finished ? 1 : 1 - (1 - progress) * (1 - progress);
    for (NSUInteger ring = 0; ring < RevenantActivityRings; ring++)
        _shown[ring] = _from[ring] + (_to[ring] - _from[ring]) * eased;
    if (finished) {
        [_timer invalidate];
        _timer = nil;
    }
    [self setNeedsDisplay];
}

- (void)drawRect:(CGRect)rect
{
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGFloat radius = MIN(CGRectGetWidth(self.bounds), CGRectGetHeight(self.bounds)) / 2;
    CGPoint center = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds));
    CGFloat width = radius * 0.2;
    CGFloat pitch = radius * 0.3;
    CGContextSetLineWidth(context, width);
    CGContextSetLineCap(context, kCGLineCapRound);
    for (NSUInteger ring = 0; ring < RevenantActivityRings; ring++) {
        CGFloat ringRadius = radius - width / 2 - pitch * ring;
        CGContextBeginPath(context);
        CGContextAddArc(context, center.x, center.y, ringRadius, -M_PI_2, M_PI_2 * 3, 0);
        [[revenant_ring_color(ring, 1) colorWithAlphaComponent:0.2] setStroke];
        CGContextStrokePath(context);

        double fraction = _shown[ring];
        if (fraction <= 0)
            continue;
        CGFloat first = MIN(fraction, 1);
        CGContextBeginPath(context);
        CGContextAddArc(context, center.x, center.y, ringRadius, -M_PI_2, -M_PI_2 + first * 2 * M_PI, 0);
        [revenant_ring_color(ring, 1) setStroke];
        CGContextStrokePath(context);

        if (fraction > 1) {
            CGFloat overflow = fmod(fraction, 1);
            CGFloat sweep = overflow == 0 ? 2 * M_PI : overflow * 2 * M_PI;
            CGContextBeginPath(context);
            CGContextAddArc(context, center.x, center.y, ringRadius, -M_PI_2, -M_PI_2 + sweep, 0);
            [revenant_ring_color(ring, 0.7) setStroke];
            CGContextStrokePath(context);
        }
    }
}

@end
