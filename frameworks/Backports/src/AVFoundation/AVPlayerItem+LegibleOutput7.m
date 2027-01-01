#include "../setup.h"
#import <AVFoundation/AVFoundation.h>
#import <objc/runtime.h>
#import "RevenantLegibleOutput.h"

static char revenant_legible_outputs_key;

@implementation AVPlayerItem (RevenantLegibleOutput7)

- (void)revenant_addOutput:(AVPlayerItemOutput *)output
{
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
    @synchronized (self) {
        NSArray *legible = objc_getAssociatedObject(self, &revenant_legible_outputs_key) ?: @[];
        return [system arrayByAddingObjectsFromArray:legible];
    }
}

- (void)revenant_selectMediaOption:(AVMediaSelectionOption *)option inMediaSelectionGroup:(AVMediaSelectionGroup *)group
{
    [self revenant_selectMediaOption:option inMediaSelectionGroup:group];
    [self revenant_selectionDidChange];
}

- (void)revenant_selectMediaOptionAutomaticallyInMediaSelectionGroup:(AVMediaSelectionGroup *)group
{
    [self revenant_selectMediaOptionAutomaticallyInMediaSelectionGroup:group];
    [self revenant_selectionDidChange];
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

REVENANT_SETUP(load, revenant_install_legible_output7)
{
    Class cls = [AVPlayerItem class];
    struct { SEL original; SEL replacement; } pairs[] = {
        {@selector(addOutput:), @selector(revenant_addOutput:)},
        {@selector(removeOutput:), @selector(revenant_removeOutput:)},
        {@selector(outputs), @selector(revenant_outputs)},
        {@selector(selectMediaOption:inMediaSelectionGroup:), @selector(revenant_selectMediaOption:inMediaSelectionGroup:)},
        {@selector(selectMediaOptionAutomaticallyInMediaSelectionGroup:), @selector(revenant_selectMediaOptionAutomaticallyInMediaSelectionGroup:)},
    };
    for (size_t index = 0; index < sizeof(pairs) / sizeof(pairs[0]); index++) {
        Method original = class_getInstanceMethod(cls, pairs[index].original);
        Method replacement = class_getInstanceMethod(cls, pairs[index].replacement);
        if (original && replacement)
            method_exchangeImplementations(original, replacement);
    }
}
