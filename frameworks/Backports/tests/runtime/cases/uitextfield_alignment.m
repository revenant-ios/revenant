#import "../app/revenant_check.h"
#import <UIKit/UIKit.h>

static UITextField *revenant_field_in(UIView *view)
{
    if ([view isKindOfClass:[UITextField class]])
        return (UITextField *)view;
    for (UIView *child in view.subviews) {
        UITextField *found = revenant_field_in(child);
        if (found)
            return found;
    }
    return nil;
}

static CGFloat revenant_distance_from_middle(UITextField *field)
{
    [field layoutIfNeeded];
    for (UIView *child in field.subviews)
        if ([child isKindOfClass:[UILabel class]])
            return fabs(CGRectGetMidY(child.frame) - CGRectGetMidY(field.bounds));
    return CGFLOAT_MAX;
}

REVENANT_CASE(uitextfield_alignment)
{
    (void)[UIApplication sharedApplication];

    UITextField *plain = [[UITextField alloc] initWithFrame:CGRectMake(0, 0, 200, 57)];
    plain.text = @"text";
    CGFloat plainDistance = revenant_distance_from_middle(plain);
    revenant_expect_true(@"a tall field made in code has its text in the middle", (plainDistance <= 2) != (BOOL)negative,
                         [NSString stringWithFormat:@"%g points away", plainDistance]);

    UISearchBar *bar = [[UISearchBar alloc] initWithFrame:CGRectMake(0, 0, 320, 44)];
    bar.text = @"text";
    [bar layoutIfNeeded];
    UITextField *search = revenant_field_in(bar);
    CGFloat searchDistance = revenant_distance_from_middle(search);
    revenant_expect_true(@"and so does the field of a search bar", (searchDistance <= 2) != (BOOL)negative,
                         [NSString stringWithFormat:@"%@, %g points away", search, searchDistance]);
}
