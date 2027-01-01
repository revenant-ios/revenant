#include "../setup.h"
#include "../revenant_impl.h"
#import "RevenantUTType.h"

UTType *BACKPORT_IMPL(UTTypeAHAP);

REVENANT_SETUP(start, revenant_uttype_catalog_17)
{
    BACKPORT_IMPL(UTTypeAHAP) = [UTType typeWithIdentifier:@"com.apple.haptics.ahap"];

    revenant_uttype_catalogue_add(@[BACKPORT_IMPL(UTTypeAHAP)]);
}
