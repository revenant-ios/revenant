#import "RevenantAssetStream.h"
#import <compression.h>
#import <string.h>

BOOL RevenantAssetIsAppleStream(RevenantSpan data)
{
    return data.length >= 4 && (!memcmp(data.bytes, "bvx-", 4) || !memcmp(data.bytes, "bvxn", 4) || !memcmp(data.bytes, "bvx1", 4) || !memcmp(data.bytes, "bvx2", 4));
}

NSData *RevenantAssetDecodeAppleStreams(RevenantSpan data, size_t limit)
{
    NSMutableData *out = [NSMutableData data];
    size_t pos = 0;
    while (pos < data.length) {
        RevenantSpan rest = RevenantSubspan(data, pos, data.length - pos);
        size_t end = 0, size = 0, output = 0;
        BOOL terminated = NO;
        while (!terminated) {
            RevenantSpan block = RevenantSubspan(rest, end, rest.length - end);
            uint32_t rawSize = 0, headerSize = 0, payloadSize = 0;
            if (block.length < 4)
                return nil;
            if (!memcmp(block.bytes, "bvx$", 4)) {
                if (output == 0)
                    return nil;
                end += 4;
                terminated = YES;
                break;
            }
            if (block.length < 8 || !RevenantReadLE32(block, 4, &rawSize))
                return nil;
            if (out.length + output > limit || rawSize > limit - out.length - output)
                return nil;
            if (!memcmp(block.bytes, "bvx-", 4)) {
                headerSize = 8;
                payloadSize = rawSize;
            } else if (!memcmp(block.bytes, "bvxn", 4) || !memcmp(block.bytes, "bvx1", 4)) {
                if (block.length < 12 || !RevenantReadLE32(block, 8, &payloadSize))
                    return nil;
                headerSize = memcmp(block.bytes, "bvx1", 4) ? 12 : 772;
            } else if (!memcmp(block.bytes, "bvx2", 4)) {
                uint64_t literal = 0, match = 0;
                if (block.length < 32 || !RevenantReadLE32(block, 24, &headerSize) || headerSize < 32 || headerSize > 752)
                    return nil;
                uint32_t low = 0, high = 0;
                RevenantReadLE32(block, 8, &low);
                RevenantReadLE32(block, 12, &high);
                literal = ((uint64_t)high << 32 | low) >> 20 & 0xfffff;
                RevenantReadLE32(block, 16, &low);
                RevenantReadLE32(block, 20, &high);
                match = ((uint64_t)high << 32 | low) >> 40 & 0xfffff;
                payloadSize = (uint32_t)(literal + match);
            } else {
                return nil;
            }
            if ((uint64_t)headerSize + payloadSize > block.length)
                return nil;
            end += headerSize + payloadSize;
            output += rawSize;
        }
        size = output;
        if (size == 0)
            return nil;
        NSMutableData *part = [NSMutableData dataWithLength:size + 1];
        size_t n = compression_decode_buffer(part.mutableBytes, size + 1, rest.bytes, end, NULL, COMPRESSION_LZFSE);
        if (n != size)
            return nil;
        [out appendBytes:part.bytes length:size];
        pos += end;
    }
    return out;
}

static const compression_algorithm RevenantCompressionLZVN = (compression_algorithm)0x900;

NSData *RevenantAssetDecompress(uint32_t encoding, RevenantSpan data, size_t limit, NSString *_Nullable *_Nullable unsupported)
{
    NSMutableData *out = [NSMutableData dataWithLength:limit];
    size_t n = 0;
    if (encoding == RevenantEncodingLZFSE || (encoding == RevenantEncodingLZVN && RevenantAssetIsAppleStream(data))) {
        return RevenantAssetDecodeAppleStreams(data, limit);
    }
    if (encoding == RevenantEncodingLZVN) {
        n = compression_decode_buffer(out.mutableBytes, limit, data.bytes, data.length, NULL, RevenantCompressionLZVN);
        if (!n)
            RevenantAssetRefuse(unsupported, @"raw LZVN that does not decode to its declared size");
    } else if (encoding == RevenantEncodingZIP) {
        RevenantSpan raw = data;
        if (data.length >= 10 && data.bytes[0] == 0x1f && data.bytes[1] == 0x8b) {
            if (data.bytes[3] != 0)
                return nil;
            raw = RevenantSubspan(data, 10, data.length - 10);
        } else if (data.length >= 2 && (data.bytes[0] & 15) == 8 && ((uint32_t)data.bytes[0] << 8 | data.bytes[1]) % 31 == 0) {
            raw = RevenantSubspan(data, 2, data.length - 2);
        }
        n = compression_decode_buffer(out.mutableBytes, limit, raw.bytes, raw.length, NULL, COMPRESSION_ZLIB);
    } else {
        return nil;
    }
    if (!n)
        return nil;
    out.length = n;
    return out;
}

