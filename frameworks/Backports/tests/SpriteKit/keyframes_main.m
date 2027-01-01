#if defined(REVENANT_HOST_BUILD)
#define SKKeyframeSequence RevenantSKKeyframeSequence
#endif

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <AppKit/AppKit.h>
#import <SpriteKit/SpriteKit.h>

static NSString *class_name(Class cls)
{
    NSString *name = NSStringFromClass(cls);
#if defined(REVENANT_HOST_BUILD)
    if ([name hasPrefix:@"Revenant"]) {
        name = [name substringFromIndex:strlen("Revenant")];
    }
#endif
    return name;
}

static void report_raise(NSString *label, void (^body)(void))
{
    @try {
        body();
        printf("%s: no exception\n", label.UTF8String);
    } @catch (NSException *exception) {
        printf("%s: raised %s\n", label.UTF8String, exception.name.UTF8String);
    }
}

static NSString *describe_value(id value)
{
    if (value == nil) {
        return @"nil";
    }
    if ([value isKindOfClass:[NSNumber class]]) {
        return [NSString stringWithFormat:@"number %.9g", [value doubleValue]];
    }
    if ([value isKindOfClass:[NSColor class]]) {
        NSColor *color = [(NSColor *)value colorUsingColorSpace:[NSColorSpace deviceRGBColorSpace]];
        return [NSString stringWithFormat:@"color %.9g %.9g %.9g %.9g", color.redComponent, color.greenComponent, color.blueComponent, color.alphaComponent];
    }
    return [NSString stringWithFormat:@"other %@", class_name([value class])];
}

static void print_sample(NSString *label, SKKeyframeSequence *sequence, CGFloat time)
{
    printf("%s t=%.9g: %s\n", label.UTF8String, time, describe_value([sequence sampleAtTime:time]).UTF8String);
}

static void print_samples(NSString *label, SKKeyframeSequence *sequence, CGFloat *times, int count)
{
    for (int i = 0; i < count; i++) {
        print_sample(label, sequence, times[i]);
    }
}

static void print_state(NSString *label, SKKeyframeSequence *sequence)
{
    printf("%s class %s count %lu interpolation %ld repeat %ld\n", label.UTF8String, class_name([sequence class]).UTF8String,
           (unsigned long)sequence.count, (long)sequence.interpolationMode, (long)sequence.repeatMode);
    for (NSUInteger i = 0; i < sequence.count; i++) {
        printf("%s key %lu time %.9g value %s\n", label.UTF8String, (unsigned long)i, [sequence getKeyframeTimeForIndex:i],
               describe_value([sequence getKeyframeValueForIndex:i]).UTF8String);
    }
}

static void print_archive(NSString *label, SKKeyframeSequence *sequence)
{
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:sequence requiringSecureCoding:NO error:nil];
    SKKeyframeSequence *decoded = [NSKeyedUnarchiver unarchivedObjectOfClass:[SKKeyframeSequence class] fromData:data error:nil];
    printf("%s archive decoded class %s\n", label.UTF8String, class_name([decoded class]).UTF8String);
    print_state([label stringByAppendingString:@" decoded"], decoded);
}

int main(int argc, char **argv)
{
    @autoreleasepool {
        if (argc == 3 && strcmp(argv[1], "write") == 0) {
            SKKeyframeSequence *written = [[SKKeyframeSequence alloc] initWithKeyframeValues:@[@0, @10, @20] times:@[@0, @1, @3]];
            written.interpolationMode = SKInterpolationModeStep;
            written.repeatMode = SKRepeatModeLoop;
            NSData *data = [NSKeyedArchiver archivedDataWithRootObject:written requiringSecureCoding:YES error:nil];
            [data writeToFile:[NSString stringWithUTF8String:argv[2]] atomically:YES];
            return 0;
        }
        if (argc == 3 && strcmp(argv[1], "read") == 0) {
            NSData *data = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[2]]];
            [NSKeyedUnarchiver setClass:[SKKeyframeSequence class] forClassName:@"SKKeyframeSequence"];
            SKKeyframeSequence *read = [NSKeyedUnarchiver unarchivedObjectOfClass:[SKKeyframeSequence class] fromData:data error:nil];
            print_state(@"read", read);
            CGFloat probes[] = {-0.5, 0, 1, 2, 3, 4};
            print_samples(@"read", read, probes, 6);
            return 0;
        }
        CGFloat times[] = {-1, -0.5, 0, 0.25, 0.5, 1, 1.5, 2, 2.5, 3, 3.5, 4, 5.5, 7, 7.5};
        int count = sizeof(times) / sizeof(times[0]);

        SKKeyframeSequence *numbers = [[SKKeyframeSequence alloc] initWithKeyframeValues:@[@0, @10, @20] times:@[@0, @1, @3]];
        print_state(@"numbers", numbers);
        print_samples(@"linear", numbers, times, count);

        numbers.interpolationMode = SKInterpolationModeStep;
        print_samples(@"step", numbers, times, count);
        numbers.interpolationMode = SKInterpolationModeLinear;

        numbers.repeatMode = SKRepeatModeLoop;
        print_samples(@"loop", numbers, times, count);
        numbers.repeatMode = SKRepeatModeClamp;

        SKKeyframeSequence *shifted = [[SKKeyframeSequence alloc] initWithKeyframeValues:@[@4, @8, @2] times:@[@2, @3, @5]];
        shifted.repeatMode = SKRepeatModeLoop;
        print_samples(@"shifted loop", shifted, times, count);
        shifted.repeatMode = SKRepeatModeClamp;
        shifted.interpolationMode = SKInterpolationModeStep;
        print_samples(@"shifted step", shifted, times, count);

        SKKeyframeSequence *colors = [[SKKeyframeSequence alloc] initWithKeyframeValues:@[[NSColor redColor], [NSColor colorWithDeviceRed:0 green:0 blue:1 alpha:0.5]] times:@[@0, @2]];
        print_samples(@"color", colors, times, count);

        SKKeyframeSequence *single = [[SKKeyframeSequence alloc] initWithKeyframeValues:@[@7] times:@[@1]];
        print_samples(@"single", single, times, count);

        SKKeyframeSequence *empty = [[SKKeyframeSequence alloc] initWithCapacity:3];
        print_state(@"empty", empty);
        print_sample(@"empty", empty, 1);

        SKKeyframeSequence *built = [[SKKeyframeSequence alloc] initWithCapacity:3];
        [built addKeyframeValue:@5 time:2];
        [built addKeyframeValue:@7 time:1];
        [built addKeyframeValue:@9 time:4];
        print_state(@"built", built);
        print_samples(@"built", built, times, count);

        [built removeLastKeyframe];
        print_state(@"after removeLast", built);
        [built setKeyframeValue:@11 forIndex:0];
        [built setKeyframeTime:1.5 forIndex:1];
        [built setKeyframeValue:@13 time:3 forIndex:0];
        print_state(@"after sets", built);
        [built removeKeyframeAtIndex:0];
        print_state(@"after removeAt", built);

        report_raise(@"remove out of range", ^{ [built removeKeyframeAtIndex:9]; });
        report_raise(@"get out of range", ^{ [built getKeyframeValueForIndex:9]; });
        report_raise(@"set time out of range", ^{ [built setKeyframeTime:1 forIndex:9]; });
        report_raise(@"mismatch", ^{ (void)[[SKKeyframeSequence alloc] initWithKeyframeValues:@[@1] times:@[@0, @1]]; });
        report_raise(@"string value", ^{ (void)[[SKKeyframeSequence alloc] initWithKeyframeValues:@[@"x"] times:@[@0]]; });

        SKKeyframeSequence *original = [[SKKeyframeSequence alloc] initWithKeyframeValues:@[@0, @10] times:@[@0, @2]];
        original.interpolationMode = SKInterpolationModeStep;
        original.repeatMode = SKRepeatModeLoop;
        SKKeyframeSequence *copy = [original copy];
        [original addKeyframeValue:@99 time:9];
        print_state(@"copy", copy);
        print_state(@"original", original);
        print_archive(@"archive", copy);
        print_archive(@"archive colors", colors);
    }
    return 0;
}
