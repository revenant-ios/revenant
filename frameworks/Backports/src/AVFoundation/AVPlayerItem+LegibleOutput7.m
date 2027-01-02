#include "../setup.h"
#include "../revenant_exchange.h"
#import <AVFoundation/AVFoundation.h>
#import <objc/runtime.h>
#import "RevenantLegibleOutput.h"
#import "RevenantPlaybackEngine.h"

static char revenant_legible_outputs_key;
static char revenant_automatic_choices_key;

static BOOL RevenantSameSelectionGroup(AVMediaSelectionGroup *first, AVMediaSelectionGroup *second)
{
    return first == second || [first.options isEqualToArray:second.options];
}

@implementation AVPlayerItem (RevenantLegibleOutput7)

- (void)revenant_addOutput:(AVPlayerItemOutput *)output
{
    RevenantRecordVideoOutput(output, self);
    if (![output isKindOfClass:[AVPlayerItemLegibleOutput class]]) {
        [self revenant_addOutput:output];
        return;
    }
    @synchronized (self) {
        NSMutableArray *outputs = objc_getAssociatedObject(self, &revenant_legible_outputs_key);
        if (!outputs) {
            outputs = [NSMutableArray array];
            objc_setAssociatedObject(self, &revenant_legible_outputs_key, outputs, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        [outputs addObject:output];
    }
    [(AVPlayerItemLegibleOutput *)output revenant_attachToItem:self];
}

- (void)revenant_removeOutput:(AVPlayerItemOutput *)output
{
    if (![output isKindOfClass:[AVPlayerItemLegibleOutput class]]) {
        [self revenant_removeOutput:output];
        return;
    }
    @synchronized (self) {
        NSMutableArray *outputs = objc_getAssociatedObject(self, &revenant_legible_outputs_key);
        [outputs removeObjectIdenticalTo:output];
    }
    [(AVPlayerItemLegibleOutput *)output revenant_detach];
}

- (NSArray *)revenant_outputs
{
    NSArray *system = [self revenant_outputs];
    NSArray *legible;
    @synchronized (self) {
        legible = objc_getAssociatedObject(self, &revenant_legible_outputs_key) ?: @[];
    }
    return RevenantVisibleOutputs(self, [system arrayByAddingObjectsFromArray:legible]);
}

- (void)revenant_selectMediaOption:(AVMediaSelectionOption *)option inMediaSelectionGroup:(AVMediaSelectionGroup *)group
{
    [self revenant_replaceAutomaticChoiceInGroup:group with:nil];
    [self revenant_selectMediaOption:option inMediaSelectionGroup:group];
    [self revenant_selectionDidChange];
}

- (void)revenant_replaceAutomaticChoiceInGroup:(AVMediaSelectionGroup *)group with:(RevenantAutomaticChoice *)choice
{
    @synchronized (self) {
        NSMutableArray *choices = objc_getAssociatedObject(self, &revenant_automatic_choices_key);
        for (RevenantAutomaticChoice *pending in [choices copy])
            if (RevenantSameSelectionGroup([pending group], group)) {
                [pending cancel];
                [choices removeObjectIdenticalTo:pending];
            }
        if (!choice)
            return;
        if (!choices) {
            choices = [NSMutableArray array];
            objc_setAssociatedObject(self, &revenant_automatic_choices_key, choices, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        [choices addObject:choice];
    }
}

- (void)revenant_finishAutomaticChoice:(RevenantAutomaticChoice *)choice
{
    @synchronized (self) {
        [objc_getAssociatedObject(self, &revenant_automatic_choices_key) removeObjectIdenticalTo:choice];
    }
}

- (void)revenant_selectionDidChange
{
    NSArray *legible;
    @synchronized (self) {
        legible = objc_getAssociatedObject(self, &revenant_legible_outputs_key) ?: @[];
    }
    for (AVPlayerItemLegibleOutput *output in legible)
        [output revenant_selectionChanged];
}

@end

REVENANT_SETUP(start, revenant_install_legible_output7)
{
    Class cls = [AVPlayerItem class];
    struct { SEL original; SEL replacement; } pairs[] = {
        {@selector(addOutput:), @selector(revenant_addOutput:)},
        {@selector(removeOutput:), @selector(revenant_removeOutput:)},
        {@selector(outputs), @selector(revenant_outputs)},
        {@selector(selectMediaOption:inMediaSelectionGroup:), @selector(revenant_selectMediaOption:inMediaSelectionGroup:)},
    };
    for (size_t index = 0; index < sizeof(pairs) / sizeof(pairs[0]); index++) {
        revenant_exchange(cls, NO, pairs[index].original, pairs[index].replacement);
    }
}
