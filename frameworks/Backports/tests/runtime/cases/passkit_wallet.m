#import "../app/revenant_check.h"
#import <PassKit/PassKit.h>
#import <UIKit/UIKit.h>
#import <objc/message.h>

typedef void (^revenant_passkit_completion)(PKPassLibraryAddPassesStatus status);

static void revenant_passkit_flag(NSString *check, BOOL ok, NSString *detail, int negative)
{
    revenant_expect_true(check, ok != (BOOL)negative, detail);
}

static NSArray *revenant_passkit_passes_of_type(PKPassLibrary *library, NSUInteger type)
{
    return ((NSArray *(*)(id, SEL, NSUInteger))objc_msgSend)(library, NSSelectorFromString(@"passesOfType:"), type);
}

static void revenant_passkit_add(PKPassLibrary *library, NSArray *passes, revenant_passkit_completion completion)
{
    ((void (*)(id, SEL, NSArray *, revenant_passkit_completion))objc_msgSend)(library, NSSelectorFromString(@"addPasses:withCompletionHandler:"), passes, completion);
}

static void revenant_passkit_pump(NSTimeInterval seconds, BOOL (^done)(void))
{
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while (!done() && [deadline timeIntervalSinceNow] > 0)
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
}

REVENANT_CASE(passkit_wallet)
{
    PKPassLibrary *library = [[PKPassLibrary alloc] init];
    BOOL available = [PKPassLibrary isPassLibraryAvailable];
    revenant_passkit_flag(@"the release reports Passbook on this iPhone", available, @"isPassLibraryAvailable is NO", negative);

    revenant_passkit_flag(@"canAddPasses is YES where Passbook is available", [PKAddPassesViewController canAddPasses],
                          @"canAddPasses is NO", negative);

    NSArray *all = [library passes];
    revenant_passkit_flag(@"the release returns its own pass array", [all isKindOfClass:[NSArray class]], @"passes is not an array", negative);

    BOOL hasPassesOfType = [library respondsToSelector:NSSelectorFromString(@"passesOfType:")];
    revenant_passkit_flag(@"passesOfType: is an instance method", hasPassesOfType, @"the library does not answer passesOfType:", negative);
    if (hasPassesOfType) {
        NSArray *barcodes = revenant_passkit_passes_of_type(library, PKPassTypeBarcode);
        revenant_passkit_flag(@"passesOfType:PKPassTypeBarcode returns the passes that are not payment passes",
                              [barcodes isKindOfClass:[NSArray class]] && barcodes.count == all.count,
                              [NSString stringWithFormat:@"%lu of %lu", (unsigned long)barcodes.count, (unsigned long)all.count], negative);
        NSArray *any = revenant_passkit_passes_of_type(library, PKPassTypeAny);
        revenant_passkit_flag(@"passesOfType:PKPassTypeAny returns every pass",
                              [any isKindOfClass:[NSArray class]] && any.count == all.count,
                              [NSString stringWithFormat:@"%lu of %lu", (unsigned long)any.count, (unsigned long)all.count], negative);
        NSArray *payment = revenant_passkit_passes_of_type(library, PKPassTypeSecureElement);
        revenant_passkit_flag(@"passesOfType:PKPassTypeSecureElement is empty without NFC",
                              [payment isKindOfClass:[NSArray class]] && payment.count == 0,
                              @"payment passes are listed", negative);
    }

    revenant_passkit_flag(@"without NFC the library lists no remote passes",
                          [library remoteSecureElementPasses].count == 0 && [library remotePaymentPasses].count == 0,
                          @"a remote pass is listed", negative);
    revenant_passkit_flag(@"without NFC no secure element pass belongs to a reader",
                          [library passesWithReaderIdentifier:@"reader"].count == 0, @"a reader pass is listed", negative);
    revenant_passkit_flag(@"without NFC secure element passes cannot be activated",
                          ![library isSecureElementPassActivationAvailable], @"activation is available", negative);

    __block NSInteger suppression = -1;
    [PKPassLibrary requestAutomaticPassPresentationSuppressionWithResponseHandler:^(PKAutomaticPassPresentationSuppressionResult result) {
        suppression = result;
    }];
    revenant_passkit_pump(2.0, ^BOOL {
        return suppression >= 0;
    });
    revenant_passkit_flag(@"suppression of automatic presentation is not supported without NFC",
                          suppression == PKAutomaticPassPresentationSuppressionResultNotSupported,
                          [NSString stringWithFormat:@"answer %ld", (long)suppression], negative);

    PKAddPassesViewController *none = [[PKAddPassesViewController alloc] initWithPasses:@[]];
    revenant_passkit_flag(@"initWithPasses: with no passes gives no controller", none == nil,
                          @"a controller was made for no passes", negative);

    __block NSInteger status = -1;
    __block int calls = 0;
    revenant_passkit_add(library, @[], ^(PKPassLibraryAddPassesStatus value) {
        status = value;
        calls++;
    });
    revenant_passkit_pump(2.0, ^BOOL {
        return calls > 0;
    });
    revenant_passkit_flag(@"addPasses: with no passes completes once with DidAddPasses",
                          calls == 1 && status == PKPassLibraryDidAddPasses,
                          [NSString stringWithFormat:@"%d calls, status %ld", calls, (long)status], negative);
}
