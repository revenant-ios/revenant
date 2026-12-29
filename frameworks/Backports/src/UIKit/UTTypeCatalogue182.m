#include "../setup.h"
#include "../revenant_impl.h"
#import "RevenantUTType.h"

UTType *BACKPORT_IMPL(UTTypeJPEGXL);

REVENANT_SETUP(start, revenant_uttype_catalog_182)
{
    BACKPORT_IMPL(UTTypeJPEGXL) = [UTType typeWithIdentifier:@"public.jpeg-xl"];

    revenant_uttype_catalogue_add(@[BACKPORT_IMPL(UTTypeJPEGXL)]);
}
