#import <Foundation/Foundation.h>
#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>
#ifdef REVENANT_BACKPORT
#import "RevenantLegibleOutput.h"
#endif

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

typedef struct { const char *text; uint32_t millis; } Sample;

static NSData *subtitleMovie(const Sample *samples, int count, uint32_t *payloadLength, uint32_t chunkOffset)
{
    NSMutableData *mdat = [NSMutableData data];
    NSMutableArray *sizes = [NSMutableArray array];
    NSMutableArray *deltas = [NSMutableArray array];
    uint32_t total = 0;
    for (int i = 0; i < count; i++) {
        NSMutableData *sample = [NSMutableData data];
        NSData *utf8 = [[NSString stringWithUTF8String:samples[i].text] dataUsingEncoding:NSUTF8StringEncoding];
        put16(sample, (uint16_t)utf8.length);
        [sample appendData:utf8];
        [sizes addObject:@(sample.length)];
        [mdat appendData:sample];
        [deltas addObject:@(samples[i].millis)];
        total += samples[i].millis;
    }
    if (payloadLength)
        *payloadLength = (uint32_t)mdat.length;
    NSMutableData *ftypBody = [NSMutableData data];
    put4(ftypBody, "isom"); put32(ftypBody, 0x200); put4(ftypBody, "isom"); put4(ftypBody, "iso2");
    NSData *ftyp = boxOf("ftyp", ftypBody);
    uint32_t matrix[9] = {0x00010000, 0, 0, 0, 0x00010000, 0, 0, 0, 0x40000000};
    NSMutableData *mvhd = [NSMutableData data];
    put32(mvhd, 0); put32(mvhd, 0); put32(mvhd, 1000); put32(mvhd, total); put32(mvhd, 0x00010000); put16(mvhd, 0x0100); putz(mvhd, 10);
    for (int i = 0; i < 9; i++) put32(mvhd, matrix[i]);
    putz(mvhd, 24); put32(mvhd, 2);
    NSMutableData *tkhd = [NSMutableData data];
    put32(tkhd, 0); put32(tkhd, 0); put32(tkhd, 1); put32(tkhd, 0); put32(tkhd, total); putz(tkhd, 8);
    put16(tkhd, 0); put16(tkhd, 1); put16(tkhd, 0); put16(tkhd, 0);
    for (int i = 0; i < 9; i++) put32(tkhd, matrix[i]);
    put32(tkhd, 0); put32(tkhd, 0);
    NSMutableData *mdhd = [NSMutableData data];
    put32(mdhd, 0); put32(mdhd, 0); put32(mdhd, 1000); put32(mdhd, total); put16(mdhd, 0x55c4); put16(mdhd, 0);
    NSMutableData *hdlr = [NSMutableData data];
    put32(hdlr, 0); put4(hdlr, "sbtl"); putz(hdlr, 12); [hdlr appendData:[@"SubtitleHandler\0" dataUsingEncoding:NSUTF8StringEncoding]];
    NSMutableData *tx3g = [NSMutableData data];
    putz(tx3g, 6); put16(tx3g, 1);
    put32(tx3g, 0); putz(tx3g, 2); putz(tx3g, 4); putz(tx3g, 8);
    put16(tx3g, 0); put16(tx3g, 0); put16(tx3g, 1); [tx3g appendBytes:"\x00\x12" length:2]; put32(tx3g, 0xffffffff);
    NSMutableData *ftabBody = [NSMutableData data];
    put16(ftabBody, 1); put16(ftabBody, 1); [ftabBody appendBytes:"\x05" length:1]; [ftabBody appendData:[@"Arial" dataUsingEncoding:NSASCIIStringEncoding]];
    [tx3g appendData:boxOf("ftab", ftabBody)];
    NSMutableData *stsd = [NSMutableData data];
    put32(stsd, 1); [stsd appendData:boxOf("tx3g", tx3g)];
    NSMutableData *stts = [NSMutableData data];
    put32(stts, (uint32_t)deltas.count);
    for (NSNumber *delta in deltas) { put32(stts, 1); put32(stts, delta.unsignedIntValue); }
    NSMutableData *stsc = [NSMutableData data];
    put32(stsc, 1); put32(stsc, 1); put32(stsc, (uint32_t)sizes.count); put32(stsc, 1);
    NSMutableData *stsz = [NSMutableData data];
    put32(stsz, 0); put32(stsz, (uint32_t)sizes.count);
    for (NSNumber *size in sizes) put32(stsz, size.unsignedIntValue);
    NSMutableData *stco = [NSMutableData data];
    put32(stco, 1); put32(stco, chunkOffset);
    NSMutableData *stbl = [NSMutableData data];
    [stbl appendData:fullBox("stsd", 0, stsd)];
    [stbl appendData:fullBox("stts", 0, stts)];
    [stbl appendData:fullBox("stsc", 0, stsc)];
    [stbl appendData:fullBox("stsz", 0, stsz)];
    [stbl appendData:fullBox("stco", 0, stco)];
    NSMutableData *dref = [NSMutableData data];
    put32(dref, 1); [dref appendData:fullBox("url ", 1, [NSData data])];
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

static NSURL *writeMovie(NSString *directory, NSString *name, const Sample *samples, int count)
{
    uint32_t payload = 0;
    NSData *probe = subtitleMovie(samples, count, &payload, 0);
    NSData *movie = subtitleMovie(samples, count, NULL, (uint32_t)(probe.length - payload));
    NSURL *url = [NSURL fileURLWithPath:[directory stringByAppendingPathComponent:name]];
    [[NSFileManager defaultManager] removeItemAtURL:url error:nil];
    [movie writeToURL:url atomically:YES];
    return url;
}

static void pump(NSTimeInterval seconds)
{
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];
}

static NSMutableArray *deliveries;

#ifdef REVENANT_BACKPORT
static int RevenantFailuresLeft;
static dispatch_semaphore_t RevenantGate;
static int RevenantHeldReads;
static int RevenantReadsStarted;

NSArray *RevenantTestReadLegibleCues(AVAsset *asset, CMPersistentTrackID trackID)
{
    RevenantReadsStarted++;
    if (RevenantFailuresLeft > 0) {
        RevenantFailuresLeft--;
        return nil;
    }
    if (RevenantHeldReads > 0 && RevenantHeldReads--)
        dispatch_semaphore_wait(RevenantGate, DISPATCH_TIME_FOREVER);
    return RevenantReadLegibleCues(asset, trackID);
}
#endif

@interface ReadDelegate : NSObject <AVPlayerItemLegibleOutputPushDelegate>
@end

@implementation ReadDelegate

- (void)legibleOutput:(AVPlayerItemLegibleOutput *)output didOutputAttributedStrings:(NSArray *)strings nativeSampleBuffers:(NSArray *)samples forItemTime:(CMTime)itemTime
{
    NSString *text = [[strings firstObject] string];
    if (text.length)
        [deliveries addObject:[NSString stringWithFormat:@"%.3f %@", CMTimeGetSeconds(itemTime), text]];
}

@end

static AVPlayerItemLegibleOutput *attach(AVPlayerItem *item)
{
    AVPlayerItemLegibleOutput *output = [[AVPlayerItemLegibleOutput alloc] initWithMediaSubtypesForNativeRepresentation:@[]];
    static ReadDelegate *delegate;
    if (!delegate)
        delegate = [[ReadDelegate alloc] init];
    [output setDelegate:delegate queue:dispatch_get_main_queue()];
    [item addOutput:output];
    return output;
}

static void finish(const char *name)
{
    for (NSString *line in deliveries)
        printf("CASE %s %s\n", name, line.UTF8String);
    printf("CASE %s count %lu\n", name, (unsigned long)deliveries.count);
    [deliveries removeAllObjects];
}

static void seekAndWait(AVPlayer *player, double seconds)
{
    __block BOOL done = NO;
    [player seekToTime:CMTimeMakeWithSeconds(seconds, 600) toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero
     completionHandler:^(BOOL finished) { done = YES; }];
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:5];
    while (!done && [until timeIntervalSinceNow] > 0)
        pump(0.01);
}

int main(int argc, char **argv)
{
    setlinebuf(stdout);
    deliveries = [NSMutableArray array];
    NSString *directory = [NSString stringWithUTF8String:argv[1]];
    const Sample one[] = {{"", 500}, {"Cue", 1000}, {"", 2500}};
    NSURL *url = writeMovie(directory, @"read.mov", one, 3);
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:url options:nil];
    AVPlayerItem *item = [AVPlayerItem playerItemWithAsset:asset];
    AVPlayer *player = [AVPlayer playerWithPlayerItem:item];
    NSDate *ready = [NSDate dateWithTimeIntervalSinceNow:10];
    while (item.status != AVPlayerItemStatusReadyToPlay && [ready timeIntervalSinceNow] > 0)
        pump(0.01);
    AVPlayerItemLegibleOutput *output = attach(item);
    pump(0.5);
    AVMediaSelectionGroup *group = [asset mediaSelectionGroupForMediaCharacteristic:AVMediaCharacteristicLegible];
    AVMediaSelectionOption *option = group.options.firstObject;

#ifdef REVENANT_BACKPORT
    RevenantFailuresLeft = 1;
#endif
    [item selectMediaOption:option inMediaSelectionGroup:group];
    [player play];
    pump(3.5);
    [player pause];
    finish("read_fails_once_play_through");
    [item removeOutput:output];

    item = [AVPlayerItem playerItemWithAsset:asset];
    player = [AVPlayer playerWithPlayerItem:item];
    ready = [NSDate dateWithTimeIntervalSinceNow:10];
    while (item.status != AVPlayerItemStatusReadyToPlay && [ready timeIntervalSinceNow] > 0)
        pump(0.01);
    output = attach(item);
    pump(0.5);
#ifdef REVENANT_BACKPORT
    RevenantGate = dispatch_semaphore_create(0);
    RevenantHeldReads = 1;
#endif
    seekAndWait(player, 0.8);
    [item selectMediaOption:option inMediaSelectionGroup:group];
    pump(1.5);
#ifdef REVENANT_BACKPORT
    dispatch_semaphore_signal(RevenantGate);
#endif
    pump(1.5);
    [player pause];
    finish("late_read_select_inside_cue");
#ifdef REVENANT_BACKPORT
    [item selectMediaOption:nil inMediaSelectionGroup:group];
    pump(0.5);
    [deliveries removeAllObjects];
    RevenantHeldReads = 1;
    [item selectMediaOption:option inMediaSelectionGroup:group];
    pump(0.5);
    [item selectMediaOption:nil inMediaSelectionGroup:group];
    pump(0.5);
    [item selectMediaOption:option inMediaSelectionGroup:group];
    pump(1.0);
    printf("SWITCH before the held read ends %lu\n", (unsigned long)deliveries.count);
    dispatch_semaphore_signal(RevenantGate);
    pump(1.0);
    printf("SWITCH after the held read ends %lu\n", (unsigned long)deliveries.count);
    [item selectMediaOption:nil inMediaSelectionGroup:group];
    pump(0.5);
    RevenantFailuresLeft = 1000;
    RevenantReadsStarted = 0;
    [item selectMediaOption:option inMediaSelectionGroup:group];
    pump(5.0);
    printf("UNREADABLE reads in five seconds %d\n", RevenantReadsStarted);
#endif
    [item removeOutput:output];
    return 0;
}
