#include "../setup.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "../RevenantProgramSDK.h"
#import "RevenantTextFieldAlignment.h"

static IMP revenant_text_field_init_original;

static BOOL revenant_text_field_is_laid_out_by_uikit(Class cls)
{
    return cls != [UITextField class] && class_getImageName(cls) == class_getImageName([UITextField class]);
}

static id revenant_text_field_init_with_frame(UITextField *field, SEL selector, CGRect frame)
{
    field = ((id (*)(id, SEL, CGRect))revenant_text_field_init_original)(field, selector, frame);
    if (revenant_text_field_is_laid_out_by_uikit(object_getClass(field)))
        return field;
    long initial = RevenantTextFieldInitialAlignment((long)field.contentVerticalAlignment);
    if (initial != (long)field.contentVerticalAlignment)
        field.contentVerticalAlignment = (UIControlContentVerticalAlignment)initial;
    return field;
}

REVENANT_SETUP(load, revenant_text_field_alignment)
{
    if (NSFoundationVersionNumber >= NSFoundationVersionNumber_iOS_7_0 || !revenant_program_linked_on_or_after(7.0, 0))
        return;
    Method method = class_getInstanceMethod([UITextField class], @selector(initWithFrame:));
    Method inherited = class_getInstanceMethod([UIView class], @selector(initWithFrame:));
    if (!method || method_getImplementation(method) == method_getImplementation(inherited))
        return;
    revenant_text_field_init_original = method_getImplementation(method);
    method_setImplementation(method, (IMP)revenant_text_field_init_with_frame);
}

