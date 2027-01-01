#import <Foundation/Foundation.h>
#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>
#import <objc/runtime.h>
#import "RevenantLegibleOutput.h"

static int gTicks = 0;
static int gDeallocs = 0;
static int gCallbacks = 0;

@interface CountingTicks : NSObject
@end

@implementation CountingTicks

- (void)revenant_countedTick
{
    gTicks++;
    [self revenant_countedTick];
}

@end

@interface CountedDelegate : NSObject <AVPlayerItemLegibleOutputPushDelegate>
@end

@implementation CountedDelegate

- (void)dealloc
{
    gDeallocs++;
}

- (void)legibleOutput:(AVPlayerItemLegibleOutput *)output didOutputAttributedStrings:(NSArray<NSAttributedString *> *)strings nativeSampleBuffers:(NSArray *)nativeSamples forItemTime:(CMTime)itemTime
{
    gCallbacks++;
}

@end

static void put32(NSMutableData *d, uint32_t v) { uint32_t b = CFSwapInt32HostToBig(v); [d appendBytes:&b length:4]; }
static void put16(NSMutableData *d, uint16_t v) { uint16_t b = CFSwapInt16HostToBig(v); [d appendBytes:&b length:2]; }
static void putz(NSMutableData *d, NSUInteger n) { [d increaseLengthBy:n]; }
static void put4(NSMutableData *d, const char *s) { [d appendBytes:s length:4]; }
static NSData *boxOf(const char *type, NSData *body)
{
    NSMutableData *box = [NSMutableData data];
    put32(box, (uint32_t)(8 + body.length));
    put4(box, type);
    [box appendData:body];
    return box;
}
static NSData *fullBox(const char *type, uint32_t flags, NSData *body)
{
    NSMutableData *d = [NSMutableData data];
    put32(d, flags);
    [d appendData:body];
    return boxOf(type, d);
}

static NSData *subtitleMovie(uint32_t chunkOffset, uint32_t *payloadLength)
{
    NSMutableData *mdat = [NSMutableData data];
    NSMutableArray *sizes = [NSMutableArray array], *deltas = [NSMutableArray array];
    NSArray *cues = @[@[@"First cue", @500, @1000], @[@"Second cue", @1800, @1000]];
    uint32_t time = 0;
    for (NSArray *cue in cues) {
        uint32_t start = [cue[1] unsignedIntValue], length = [cue[2] unsignedIntValue];
        if (start > time) {
            NSMutableData *empty = [NSMutableData data];
            put16(empty, 0);
            [sizes addObject:@(empty.length)];
            [mdat appendData:empty];
            [deltas addObject:@(start - time)];
            time = start;
        }
        NSData *text = [cue[0] dataUsingEncoding:NSUTF8StringEncoding];
        NSMutableData *sample = [NSMutableData data];
        put16(sample, (uint16_t)text.length);
        [sample appendData:text];
        [sizes addObject:@(sample.length)];
        [mdat appendData:sample];
        [deltas addObject:@(length)];
        time = start + length;
    }
    NSMutableData *end = [NSMutableData data];
    put16(end, 0);
    [sizes addObject:@(end.length)];
    [mdat appendData:end];
    [deltas addObject:@(0)];
    if (payloadLength)
        *payloadLength = (uint32_t)mdat.length;

    NSMutableData *ftypBody = [NSMutableData data];
    put4(ftypBody, "isom");
    put32(ftypBody, 0x200);
    put4(ftypBody, "isom");
    put4(ftypBody, "iso2");
    NSData *ftyp = boxOf("ftyp", ftypBody);

    const uint32_t duration = 2800;
    uint32_t matrix[9] = {0x00010000, 0, 0, 0, 0x00010000, 0, 0, 0, 0x40000000};
    NSMutableData *mvhd = [NSMutableData data];
    put32(mvhd, 0); put32(mvhd, 0); put32(mvhd, 1000); put32(mvhd, duration); put32(mvhd, 0x00010000); put16(mvhd, 0x0100); putz(mvhd, 10);
    for (int i = 0; i < 9; i++)
        put32(mvhd, matrix[i]);
    putz(mvhd, 24);
    put32(mvhd, 2);
    NSMutableData *tkhd = [NSMutableData data];
    put32(tkhd, 0); put32(tkhd, 0); put32(tkhd, 1); put32(tkhd, 0); put32(tkhd, duration); putz(tkhd, 8);
    put16(tkhd, 0); put16(tkhd, 0); put16(tkhd, 0); put16(tkhd, 0);
    for (int i = 0; i < 9; i++)
        put32(tkhd, matrix[i]);
    put32(tkhd, 0); put32(tkhd, 0);
    NSMutableData *mdhd = [NSMutableData data];
    put32(mdhd, 0); put32(mdhd, 0); put32(mdhd, 1000); put32(mdhd, duration); put16(mdhd, 0x55c4); put16(mdhd, 0);
    NSMutableData *hdlr = [NSMutableData data];
    put32(hdlr, 0); put4(hdlr, "sbtl"); putz(hdlr, 12); [hdlr appendData:[@"SubtitleHandler\0" dataUsingEncoding:NSUTF8StringEncoding]];
    NSMutableData *tx3g = [NSMutableData data];
    putz(tx3g, 6); put16(tx3g, 1);
    put32(tx3g, 0); putz(tx3g, 2); putz(tx3g, 4); putz(tx3g, 8);
    put16(tx3g, 0); put16(tx3g, 0); put16(tx3g, 1); [tx3g appendBytes:"\x00\x12" length:2]; put32(tx3g, 0xffffffff);
    NSMutableData *stsd = [NSMutableData data];
    put32(stsd, 1);
    [stsd appendData:boxOf("tx3g", tx3g)];
    NSMutableData *stts = [NSMutableData data];
    put32(stts, (uint32_t)deltas.count);
    for (NSNumber *delta in deltas) {
        put32(stts, 1);
        put32(stts, delta.unsignedIntValue);
    }
    NSMutableData *stsc = [NSMutableData data];
    put32(stsc, 1); put32(stsc, 1); put32(stsc, (uint32_t)sizes.count); put32(stsc, 1);
    NSMutableData *stsz = [NSMutableData data];
    put32(stsz, 0); put32(stsz, (uint32_t)sizes.count);
    for (NSNumber *size in sizes)
        put32(stsz, size.unsignedIntValue);
    NSMutableData *stco = [NSMutableData data];
    put32(stco, 1); put32(stco, chunkOffset);
    NSMutableData *stbl = [NSMutableData data];
    [stbl appendData:fullBox("stsd", 0, stsd)];
    [stbl appendData:fullBox("stts", 0, stts)];
    [stbl appendData:fullBox("stsc", 0, stsc)];
    [stbl appendData:fullBox("stsz", 0, stsz)];
    [stbl appendData:fullBox("stco", 0, stco)];
    NSMutableData *dref = [NSMutableData data];
    put32(dref, 1);
    [dref appendData:fullBox("url ", 1, [NSData data])];
    NSMutableData *minf = [NSMutableData data];
    [minf appendData:fullBox("nmhd", 0, [NSData data])];
    [minf appendData:boxOf("dinf", fullBox("dref", 0, dref))];
    [minf appendData:boxOf("stbl", stbl)];
    NSMutableData *mdia = [NSMutableData data];
    [mdia appendData:fullBox("mdhd", 0, mdhd)];
    [mdia appendData:fullBox("hdlr", 0, hdlr)];
    [mdia appendData:boxOf("minf", minf)];
    NSMutableData *trak = [NSMutableData data];
    [trak appendData:fullBox("tkhd", 3, tkhd)];
    [trak appendData:boxOf("mdia", mdia)];
    NSMutableData *moov = [NSMutableData data];
    [moov appendData:fullBox("mvhd", 0, mvhd)];
    [moov appendData:boxOf("trak", trak)];
    NSMutableData *movie = [NSMutableData data];
    [movie appendData:ftyp];
    [movie appendData:boxOf("moov", moov)];
    [movie appendData:boxOf("mdat", mdat)];
    return movie;
}

static NSURL *writeSubtitleMovie(NSURL *url)
{
    uint32_t payload = 0;
    NSData *probe = subtitleMovie(0, &payload);
    uint32_t offset = (uint32_t)(probe.length - payload);
    NSData *movie = subtitleMovie(offset, NULL);
    [[NSFileManager defaultManager] removeItemAtURL:url error:nil];
    return [movie writeToURL:url atomically:YES] ? url : nil;
}

static void pump(NSTimeInterval seconds)
{
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];
}

int main(int argc, char **argv)
{
    setlinebuf(stdout);
    @autoreleasepool {
        Method original = class_getInstanceMethod([AVPlayerItemLegibleOutput class], @selector(revenant_tick));
        Method counted = class_getInstanceMethod([CountingTicks class], @selector(revenant_countedTick));
        if (original && counted && class_getInstanceMethod([CountingTicks class], @selector(revenant_countedTick))) {
            Class target = [AVPlayerItemLegibleOutput class];
            IMP countedIMP = method_getImplementation(counted);
            class_addMethod(target, @selector(revenant_countedTick), countedIMP, method_getTypeEncoding(counted));
            Method added = class_getInstanceMethod(target, @selector(revenant_countedTick));
            method_exchangeImplementations(original, added);
        }

        {
            AVPlayerItemLegibleOutput *output = [[AVPlayerItemLegibleOutput alloc] initWithMediaSubtypesForNativeRepresentation:@[]];
            @autoreleasepool {
                CountedDelegate *delegate = [[CountedDelegate alloc] init];
                [output setDelegate:delegate queue:dispatch_get_main_queue()];
            }
            printf("CHECK weakDelegate deallocs %d delegateNil %d\n", gDeallocs, output.delegate == nil);
        }

        NSData *big = [NSData dataWithBytes:(uint8_t[]){0xFE, 0xFF, 0x00, 0x48, 0x00, 0xE9, 0x00, 0x6C, 0x00, 0x6C, 0x00, 0x6F} length:12];
        NSData *little = [NSData dataWithBytes:(uint8_t[]){0xFF, 0xFE, 0x48, 0x00, 0xE9, 0x00, 0x6C, 0x00, 0x6C, 0x00, 0x6F, 0x00} length:12];
        printf("CHECK utf16 big %s little %s\n", [RevenantLegibleText(big) UTF8String], [RevenantLegibleText(little) UTF8String]);

        NSURL *url = argc > 1 ? [NSURL fileURLWithPath:[NSString stringWithUTF8String:argv[1]]]
            : writeSubtitleMovie([NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"legible-defects.mov"]]);
        AVPlayerItem *item = [AVPlayerItem playerItemWithURL:url];
        AVPlayer *player = [AVPlayer playerWithPlayerItem:item];
        AVPlayerItemLegibleOutput *legible = [[AVPlayerItemLegibleOutput alloc] initWithMediaSubtypesForNativeRepresentation:@[]];
        CountedDelegate *sink = [[CountedDelegate alloc] init];
        [legible setDelegate:sink queue:dispatch_get_main_queue()];
        [item addOutput:legible];
        NSDate *ready = [NSDate dateWithTimeIntervalSinceNow:10];
        while (item.status != AVPlayerItemStatusReadyToPlay && [ready timeIntervalSinceNow] > 0)
            pump(0.01);
        if (argc > 2 && strcmp(argv[2], "select") == 0) {
            AVMediaSelectionGroup *group = [item.asset mediaSelectionGroupForMediaCharacteristic:AVMediaCharacteristicLegible];
            BOOL selectable = [item respondsToSelector:@selector(selectMediaOption:inMediaSelectionGroup:)];
            if (group.options.count && selectable)
                [item selectMediaOption:group.options.firstObject inMediaSelectionGroup:group];
            printf("CHECK selection options %lu selectable %d item %ld\n", (unsigned long)group.options.count, selectable, (long)item.status);
        }
        gTicks = 0;
        gCallbacks = 0;
        [player play];
        pump(3.0);
        printf("CHECK playingNoSelection callbacks %d ticksPerSecond %.1f itemTime %.2f\n", gCallbacks, gTicks / 3.0, CMTimeGetSeconds(item.currentTime));
        [player pause];
        gTicks = 0;
        pump(3.0);
        printf("CHECK pausedNoSelection ticksPerSecond %.1f\n", gTicks / 3.0);
        if (argc == 1)
            [[NSFileManager defaultManager] removeItemAtURL:url error:nil];
    }
    return 0;
}
