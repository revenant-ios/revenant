#import <Foundation/Foundation.h>
#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>
#import <CoreVideo/CoreVideo.h>
#import "RevenantLegibleOutput.h"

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

static void pump(NSTimeInterval seconds)
{
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];
}

static void waitFor(dispatch_semaphore_t semaphore, NSTimeInterval seconds)
{
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while (dispatch_semaphore_wait(semaphore, DISPATCH_TIME_NOW) != 0 && [until timeIntervalSinceNow] > 0)
        pump(0.01);
}

static NSData *subtitleMovie(NSString *text, uint32_t *payloadLength, uint32_t chunkOffset)
{
    NSMutableData *mdat = [NSMutableData data];
    NSMutableArray *sizes = [NSMutableArray array], *deltas = [NSMutableArray array];
    NSMutableData *empty = [NSMutableData data];
    put16(empty, 0);
    [sizes addObject:@(empty.length)]; [mdat appendData:empty]; [deltas addObject:@(500)];
    NSData *utf8 = [text dataUsingEncoding:NSUTF8StringEncoding];
    NSMutableData *sample = [NSMutableData data];
    put16(sample, (uint16_t)utf8.length);
    [sample appendData:utf8];
    [sizes addObject:@(sample.length)]; [mdat appendData:sample]; [deltas addObject:@(1000)];
    NSMutableData *end = [NSMutableData data];
    put16(end, 0);
    [sizes addObject:@(end.length)]; [mdat appendData:end]; [deltas addObject:@(1500)];
    if (payloadLength)
        *payloadLength = (uint32_t)mdat.length;

    NSMutableData *ftypBody = [NSMutableData data];
    put4(ftypBody, "isom"); put32(ftypBody, 0x200); put4(ftypBody, "isom"); put4(ftypBody, "iso2");
    NSData *ftyp = boxOf("ftyp", ftypBody);
    const uint32_t duration = 2500;
    uint32_t matrix[9] = {0x00010000, 0, 0, 0, 0x00010000, 0, 0, 0, 0x40000000};
    NSMutableData *mvhd = [NSMutableData data];
    put32(mvhd, 0); put32(mvhd, 0); put32(mvhd, 1000); put32(mvhd, duration); put32(mvhd, 0x00010000); put16(mvhd, 0x0100); putz(mvhd, 10);
    for (int i = 0; i < 9; i++) put32(mvhd, matrix[i]);
    putz(mvhd, 24); put32(mvhd, 2);
    NSMutableData *tkhd = [NSMutableData data];
    put32(tkhd, 0); put32(tkhd, 0); put32(tkhd, 1); put32(tkhd, 0); put32(tkhd, duration); putz(tkhd, 8);
    put16(tkhd, 0); put16(tkhd, 1); put16(tkhd, 0); put16(tkhd, 0);
    for (int i = 0; i < 9; i++) put32(tkhd, matrix[i]);
    put32(tkhd, 0); put32(tkhd, 0);
    NSMutableData *mdhd = [NSMutableData data];
    put32(mdhd, 0); put32(mdhd, 0); put32(mdhd, 1000); put32(mdhd, duration); put16(mdhd, 0x55c4); put16(mdhd, 0);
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

static NSURL *writeSubtitleFile(NSString *name, NSString *text)
{
    uint32_t payload = 0;
    NSData *probe = subtitleMovie(text, &payload, 0);
    NSData *movie = subtitleMovie(text, NULL, (uint32_t)(probe.length - payload));
    NSURL *url = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:name]];
    [[NSFileManager defaultManager] removeItemAtURL:url error:nil];
    [movie writeToURL:url atomically:YES];
    return url;
}

static NSString *optionLanguage(AVMediaSelectionOption *option)
{
    return [[option.locale objectForKey:NSLocaleLanguageCode] description] ?: @"none";
}

static NSURL *writeVideoFile(NSString *name)
{
    NSURL *url = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:name]];
    [[NSFileManager defaultManager] removeItemAtURL:url error:nil];
    AVAssetWriter *writer = [AVAssetWriter assetWriterWithURL:url fileType:AVFileTypeQuickTimeMovie error:nil];
    AVAssetWriterInput *input = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeVideo outputSettings:@{
        AVVideoCodecKey: AVVideoCodecH264, AVVideoWidthKey: @320, AVVideoHeightKey: @240}];
    input.expectsMediaDataInRealTime = NO;
    AVAssetWriterInputPixelBufferAdaptor *adaptor = [AVAssetWriterInputPixelBufferAdaptor assetWriterInputPixelBufferAdaptorWithAssetWriterInput:input
        sourcePixelBufferAttributes:@{(id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA)}];
    [writer addInput:input];
    [writer startWriting];
    [writer startSessionAtSourceTime:kCMTimeZero];
    for (int frame = 0; frame < 30; frame++) {
        while (!input.readyForMoreMediaData)
            [NSThread sleepForTimeInterval:0.001];
        CVPixelBufferRef buffer = NULL;
        if (adaptor.pixelBufferPool)
            CVPixelBufferPoolCreatePixelBuffer(NULL, adaptor.pixelBufferPool, &buffer);
        else
            CVPixelBufferCreate(NULL, 320, 240, kCVPixelFormatType_32BGRA, NULL, &buffer);
        CVPixelBufferLockBaseAddress(buffer, 0);
        memset(CVPixelBufferGetBaseAddress(buffer), 60 + frame, CVPixelBufferGetDataSize(buffer));
        CVPixelBufferUnlockBaseAddress(buffer, 0);
        [adaptor appendPixelBuffer:buffer withPresentationTime:CMTimeMake(frame, 12)];
        CVPixelBufferRelease(buffer);
    }
    [input markAsFinished];
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    [writer finishWritingWithCompletionHandler:^{ dispatch_semaphore_signal(done); }];
    waitFor(done, 30);
    if (writer.status != AVAssetWriterStatusCompleted) {
        fprintf(stderr, "video writer failed: %s\n", [[writer.error description] UTF8String]);
        exit(1);
    }
    return url;
}

static NSURL *writeAudioFile(NSString *name)
{
    NSURL *url = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:name]];
    [[NSFileManager defaultManager] removeItemAtURL:url error:nil];
    AVAssetWriter *writer = [AVAssetWriter assetWriterWithURL:url fileType:AVFileTypeQuickTimeMovie error:nil];
    AudioChannelLayout layout = {0};
    layout.mChannelLayoutTag = kAudioChannelLayoutTag_Mono;
    AVAssetWriterInput *input = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeAudio outputSettings:@{
        AVFormatIDKey: @(kAudioFormatMPEG4AAC), AVSampleRateKey: @44100, AVNumberOfChannelsKey: @1, AVEncoderBitRateKey: @64000,
        AVChannelLayoutKey: [NSData dataWithBytes:&layout length:sizeof layout]}];
    input.expectsMediaDataInRealTime = NO;
    [writer addInput:input];
    [writer startWriting];
    [writer startSessionAtSourceTime:kCMTimeZero];
    const int rate = 44100, total = rate * 2;
    int16_t *pcm = calloc(total, sizeof(int16_t));
    for (int i = 0; i < total; i++)
        pcm[i] = (int16_t)(6000 * sin(2 * M_PI * 440 * i / (double)rate));
    CMBlockBufferRef block = NULL;
    CMBlockBufferCreateWithMemoryBlock(NULL, pcm, total * 2, kCFAllocatorMalloc, NULL, 0, total * 2, 0, &block);
    AudioStreamBasicDescription description = {rate, kAudioFormatLinearPCM, kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked, 2, 1, 2, 1, 16, 0};
    CMAudioFormatDescriptionRef format = NULL;
    CMAudioFormatDescriptionCreate(NULL, &description, 0, NULL, 0, NULL, NULL, &format);
    CMSampleBufferRef sample = NULL;
    CMSampleBufferCreate(NULL, block, true, NULL, NULL, format, total, 0, NULL, 0, NULL, &sample);
    while (!input.readyForMoreMediaData)
        [NSThread sleepForTimeInterval:0.001];
    [input appendSampleBuffer:sample];
    [input markAsFinished];
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    [writer finishWritingWithCompletionHandler:^{ dispatch_semaphore_signal(done); }];
    waitFor(done, 30);
    return url;
}

static NSString *cueFor(NSString *language)
{
    return [NSString stringWithFormat:@"Cue %@", language];
}

static uint32_t be32(NSData *d, NSUInteger at)
{
    const uint8_t *b = d.bytes;
    return ((uint32_t)b[at] << 24) | ((uint32_t)b[at + 1] << 16) | ((uint32_t)b[at + 2] << 8) | b[at + 3];
}

static void setBe32(NSMutableData *d, NSUInteger at, uint32_t v)
{
    uint8_t *b = d.mutableBytes;
    b[at] = v >> 24; b[at + 1] = v >> 16; b[at + 2] = v >> 8; b[at + 3] = v;
}

static NSArray *topLevelBoxes(NSData *d)
{
    NSMutableArray *boxes = [NSMutableArray array];
    NSUInteger at = 0;
    while (at + 8 <= d.length) {
        uint32_t size = be32(d, at);
        char type[5] = {0};
        memcpy(type, (const uint8_t *)d.bytes + at + 4, 4);
        if (size < 8 || at + size > d.length)
            break;
        [boxes addObject:@{@"type": [NSString stringWithUTF8String:type], @"at": @(at), @"size": @(size)}];
        at += size;
    }
    return boxes;
}

static NSArray *childBoxes(NSData *container)
{
    NSMutableArray *children = [NSMutableArray array];
    NSUInteger at = 8;
    while (at + 8 <= container.length) {
        uint32_t size = be32(container, at);
        if (size < 8 || at + size > container.length)
            break;
        [children addObject:[container subdataWithRange:NSMakeRange(at, size)]];
        at += size;
    }
    return children;
}

static NSData *boxNamed(NSData *container, const char *type)
{
    for (NSData *child in childBoxes(container))
        if (memcmp((const uint8_t *)child.bytes + 4, type, 4) == 0)
            return child;
    return nil;
}

static NSUInteger markerAt(NSData *box, const char *marker)
{
    const uint8_t *b = box.bytes;
    for (NSUInteger i = 4; i + 4 <= box.length; i++)
        if (memcmp(b + i, marker, 4) == 0)
            return i - 4;
    return NSNotFound;
}

static void shiftChunkOffsets(NSMutableData *trak, int64_t delta)
{
    NSUInteger stco = markerAt(trak, "stco");
    if (stco != NSNotFound) {
        uint32_t count = be32(trak, stco + 12);
        for (uint32_t i = 0; i < count; i++) {
            NSUInteger at = stco + 16 + 4 * i;
            setBe32(trak, at, (uint32_t)(be32(trak, at) + delta));
        }
    }
}

static uint32_t languageCodeOf(NSString *language)
{
    if ([language isEqualToString:@"eng"]) return 0x15c7;
    if ([language isEqualToString:@"fra"]) return 0x1a41;
    if ([language isEqualToString:@"deu"]) return 0x10b5;
    return 0x55c4;
}

static NSData *firstMediaBox(NSData *movie, const char *type)
{
    for (NSDictionary *box in topLevelBoxes(movie))
        if ([box[@"type"] isEqualToString:[NSString stringWithUTF8String:type]])
            return [movie subdataWithRange:NSMakeRange([box[@"at"] unsignedIntegerValue], [box[@"size"] unsignedIntegerValue])];
    return nil;
}

// Returns the single track of a generated file with its id and language set, and the sample bytes of its mdat.
static void extractTrack(NSURL *file, uint32_t trackID, NSString *language, NSData **trakOut, NSData **payloadOut, uint32_t *payloadStartOut)
{
    NSData *movie = [NSData dataWithContentsOfURL:file];
    NSData *moov = firstMediaBox(movie, "moov");
    NSData *mdat = firstMediaBox(movie, "mdat");
    for (NSDictionary *box in topLevelBoxes(movie))
        if ([box[@"type"] isEqualToString:@"mdat"])
            *payloadStartOut = (uint32_t)([box[@"at"] unsignedIntegerValue] + 8);
    NSMutableData *trak = [boxNamed(moov, "trak") mutableCopy];
    setBe32(trak, markerAt(trak, "tkhd") + 20, trackID);
    if (language) {
        uint32_t code = languageCodeOf(language);
        uint8_t *b = trak.mutableBytes;
        NSUInteger mdhd = markerAt(trak, "mdhd");
        b[mdhd + 28] = code >> 8;
        b[mdhd + 29] = code & 0xff;
    }
    *trakOut = trak;
    *payloadOut = [mdat subdataWithRange:NSMakeRange(8, mdat.length - 8)];
}

static void relocateChunks(NSMutableData *trak, uint32_t oldBase, uint32_t newBase)
{
    NSUInteger stco = markerAt(trak, "stco");
    uint32_t count = be32(trak, stco + 12);
    for (uint32_t i = 0; i < count; i++) {
        NSUInteger at = stco + 16 + 4 * i;
        setBe32(trak, at, newBase + (be32(trak, at) - oldBase));
    }
}

static NSURL *muxSubtitleTracks(NSURL *video, NSArray *languages, NSArray *cues)
{
    NSData *movie = [NSData dataWithContentsOfURL:video];
    NSData *videoMoov = firstMediaBox(movie, "moov");
    NSData *ftyp = firstMediaBox(movie, "ftyp");
    NSMutableArray *others = [NSMutableArray array];
    for (NSDictionary *box in topLevelBoxes(movie)) {
        NSString *type = box[@"type"];
        if ([type isEqualToString:@"moov"] || [type isEqualToString:@"ftyp"])
            continue;
        [others addObject:[movie subdataWithRange:NSMakeRange([box[@"at"] unsignedIntegerValue], [box[@"size"] unsignedIntegerValue])]];
    }
    NSMutableData *mvhd = [boxNamed(videoMoov, "mvhd") mutableCopy];
    NSMutableData *videoTrak = [boxNamed(videoMoov, "trak") mutableCopy];
    NSMutableArray *traks = [NSMutableArray array];
    NSMutableArray *payloads = [NSMutableArray array];
    NSMutableArray *payloadStarts = [NSMutableArray array];
    for (NSUInteger i = 0; i < languages.count; i++) {
        NSURL *file = writeSubtitleFile([NSString stringWithFormat:@"legible-tracks-%@.mov", languages[i]], cues[i]);
        NSData *trak = nil, *payload = nil;
        uint32_t start = 0;
        extractTrack(file, (uint32_t)(10 + i), languages[i], &trak, &payload, &start);
        [traks addObject:[trak mutableCopy]];
        [payloads addObject:payload];
        [payloadStarts addObject:@(start)];
    }
    NSURL *audio = writeAudioFile(@"legible-tracks-audio.mov");
    NSData *audioTrak = nil, *audioPayload = nil;
    uint32_t audioStart = 0;
    extractTrack(audio, 20, nil, &audioTrak, &audioPayload, &audioStart);
    [traks addObject:[audioTrak mutableCopy]];
    [payloads addObject:audioPayload];
    [payloadStarts addObject:@(audioStart)];
    setBe32(mvhd, mvhd.length - 4, 21);
    NSMutableData *sampleData = [NSMutableData data];
    NSMutableArray *offsets = [NSMutableArray array];
    for (NSData *payload in payloads) {
        [offsets addObject:@(sampleData.length)];
        [sampleData appendData:payload];
    }
    NSMutableData *moovBody = [NSMutableData data];
    [moovBody appendData:mvhd];
    [moovBody appendData:videoTrak];
    for (NSMutableData *trak in traks)
        [moovBody appendData:trak];
    // The video track's chunk offsets move by the growth of moov; the appended tracks point at the new mdat.
    NSUInteger newMoov = 8 + moovBody.length;
    NSUInteger oldStart = 0, newStart = ftyp.length + newMoov;
    BOOL found = NO;
    for (NSDictionary *box in topLevelBoxes(movie)) {
        if ([box[@"type"] isEqualToString:@"mdat"] && !found) {
            oldStart = [box[@"at"] unsignedIntegerValue];
            found = YES;
            break;
        }
        if (![box[@"type"] isEqualToString:@"moov"] && ![box[@"type"] isEqualToString:@"ftyp"])
            newStart += [box[@"size"] unsignedIntegerValue];
    }
    shiftChunkOffsets(videoTrak, (int64_t)newStart - (int64_t)oldStart);
    moovBody = [NSMutableData data];
    [moovBody appendData:mvhd];
    [moovBody appendData:videoTrak];
    for (NSMutableData *trak in traks)
        [moovBody appendData:trak];
    NSMutableData *out = [NSMutableData data];
    [out appendData:ftyp];
    [out appendData:boxOf("moov", moovBody)];
    for (NSData *other in others)
        [out appendData:other];
    NSUInteger sampleStart = out.length + 8;
    for (NSUInteger i = 0; i < traks.count; i++)
        relocateChunks(traks[i], [payloadStarts[i] unsignedIntValue], (uint32_t)(sampleStart + [offsets[i] unsignedIntegerValue]));
    // The moov was already emitted with the old chunk offsets for the appended tracks, so it is emitted again.
    out = [NSMutableData data];
    moovBody = [NSMutableData data];
    [moovBody appendData:mvhd];
    [moovBody appendData:videoTrak];
    for (NSMutableData *trak in traks)
        [moovBody appendData:trak];
    [out appendData:ftyp];
    [out appendData:boxOf("moov", moovBody)];
    for (NSData *other in others)
        [out appendData:other];
    [out appendData:boxOf("mdat", sampleData)];
    NSURL *muxed = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"legible-tracks.mov"]];
    [[NSFileManager defaultManager] removeItemAtURL:muxed error:nil];
    [out writeToURL:muxed atomically:YES];
    return muxed;
}

@interface TrackSink : NSObject <AVPlayerItemLegibleOutputPushDelegate>
@property (nonatomic, strong) NSMutableArray *texts;
@property (nonatomic, strong) NSMutableArray *arrivals;
@end

@implementation TrackSink

- (void)legibleOutput:(AVPlayerItemLegibleOutput *)output didOutputAttributedStrings:(NSArray<NSAttributedString *> *)strings nativeSampleBuffers:(NSArray *)nativeSamples forItemTime:(CMTime)itemTime
{
    [self.arrivals addObject:@(CMTimeGetSeconds(itemTime))];
    for (NSAttributedString *string in strings)
        if (string.string.length)
            [self.texts addObject:string.string];
}

@end

static NSString *languageOf(AVAsset *asset, CMPersistentTrackID trackID)
{
    AVAssetTrack *track = [asset trackWithTrackID:trackID];
    return track.languageCode ?: @"none";
}

int main(int argc, char **argv)
{
    setlinebuf(stdout);
    if (argc < 2) {
        fprintf(stderr, "usage: legible_tracks MOVIE\n");
        return 2;
    }
    @autoreleasepool {
        NSString *moviePath = [NSString stringWithUTF8String:argv[1]];
        NSURL *file = [NSURL fileURLWithPath:moviePath];
        if (![[NSFileManager defaultManager] fileExistsAtPath:moviePath]) {
            NSURL *video = writeVideoFile(@"legible-tracks-video.mov");
            NSURL *muxed = muxSubtitleTracks(video, @[@"deu", @"eng", @"fra"], @[@"Cue deu", @"Cue eng", @"Cue fra"]);
            NSError *error = nil;
            if (![[NSFileManager defaultManager] moveItemAtURL:muxed toURL:file error:&error]) {
                fprintf(stderr, "cannot write %s: %s\n", argv[1], [[error description] UTF8String]);
                return 1;
            }
            [[NSFileManager defaultManager] removeItemAtURL:video error:nil];
        }
        AVURLAsset *asset = [AVURLAsset URLAssetWithURL:file options:nil];
        dispatch_semaphore_t loaded = dispatch_semaphore_create(0);
        [asset loadValuesAsynchronouslyForKeys:@[@"availableMediaCharacteristicsWithMediaSelectionOptions", @"tracks"] completionHandler:^{ dispatch_semaphore_signal(loaded); }];
        waitFor(loaded, 30);
        AVMediaSelectionGroup *group = [asset mediaSelectionGroupForMediaCharacteristic:AVMediaCharacteristicLegible];
        NSMutableArray *optionLanguages = [NSMutableArray array];
        for (AVMediaSelectionOption *option in group.options) {
            NSNumber *trackID = [option respondsToSelector:@selector(trackID)] ? @([(id)option trackID]) : nil;
            [optionLanguages addObject:optionLanguage(option)];
            printf("OPTION index %lu language %s trackID %s\n", (unsigned long)[optionLanguages count] - 1, [optionLanguage(option) UTF8String],
                   trackID ? [[trackID description] UTF8String] : "none");
        }
        NSMutableArray *trackLanguages = [NSMutableArray array];
        for (AVAssetTrack *track in [asset tracksWithMediaType:AVMediaTypeSubtitle])
            [trackLanguages addObject:track.languageCode ?: @"none"];
        printf("ORDER options %s tracks %s\n", [[optionLanguages componentsJoinedByString:@","] UTF8String],
               [[trackLanguages componentsJoinedByString:@","] UTF8String]);

        for (AVMediaSelectionOption *option in group.options) {
            AVPlayerItem *item = [AVPlayerItem playerItemWithAsset:asset];
            AVPlayer *player = [AVPlayer playerWithPlayerItem:item];
            TrackSink *sink = [[TrackSink alloc] init];
            sink.texts = [NSMutableArray array];
            sink.arrivals = [NSMutableArray array];
            AVPlayerItemLegibleOutput *output = [[AVPlayerItemLegibleOutput alloc] initWithMediaSubtypesForNativeRepresentation:@[]];
            [output setDelegate:sink queue:dispatch_get_main_queue()];
            [item addOutput:output];
            NSDate *ready = [NSDate dateWithTimeIntervalSinceNow:60];
            while (item.status != AVPlayerItemStatusReadyToPlay && [ready timeIntervalSinceNow] > 0)
                pump(0.01);
            if (item.status != AVPlayerItemStatusReadyToPlay) {
                fprintf(stderr, "the player did not get ready in 60 s: %s\n", [[item.error description] UTF8String]);
                return 1;
            }
            [item selectMediaOption:option inMediaSelectionGroup:group];
            NSDate *arrived = [NSDate dateWithTimeIntervalSinceNow:60];
            while (sink.arrivals.count == 0 && [arrived timeIntervalSinceNow] > 0)
                pump(0.01);
            [player play];
            CMTime end = CMTimeSubtract(item.duration, CMTimeMake(1, 10));
            NSDate *played = [NSDate dateWithTimeIntervalSinceNow:60];
            while (CMTimeCompare(item.currentTime, end) < 0 && [played timeIntervalSinceNow] > 0)
                pump(0.05);
            if (CMTimeCompare(item.currentTime, end) < 0) {
                fprintf(stderr, "the movie did not play to its end in 60 s: it stopped at %.2f s\n", CMTimeGetSeconds(item.currentTime));
                return 1;
            }
            NSDate *delivered = [NSDate dateWithTimeIntervalSinceNow:5];
            while (sink.texts.count == 0 && [delivered timeIntervalSinceNow] > 0)
                pump(0.05);
            pump(0.25);
            [player pause];
            printf("DELIVERED language %s texts %s\n", [optionLanguage(option) UTF8String],
                   [[sink.texts componentsJoinedByString:@"|"] UTF8String]);
            [item removeOutput:output];
        }
    }
    return 0;
}
