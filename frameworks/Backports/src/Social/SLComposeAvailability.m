#import <Social/Social.h>
#import "../revenant_alias.h"
#import "../setup.h"

#pragma clang diagnostic ignored "-Wdeprecated-declarations"

static IMP revenant_social_system_available;

static BOOL revenant_social_service_is_missing(NSString *serviceType)
{
    return [serviceType isEqualToString:SLServiceTypeTencentWeibo] || [serviceType isEqualToString:SLServiceTypeLinkedIn];
}

static BOOL revenant_social_is_available(id self, SEL _cmd, NSString *serviceType)
{
    if (revenant_social_service_is_missing(serviceType))
        return NO;
    return ((BOOL (*)(id, SEL, NSString *))revenant_social_system_available)(self, _cmd, serviceType);
}

REVENANT_SETUP(start, revenant_social_install)
{
    IMP system = REVENANT_ALIAS_WRAP(SLComposeViewController, @selector(isAvailableForServiceType:), (IMP)revenant_social_is_available);
    if (system)
        revenant_social_system_available = system;
}
