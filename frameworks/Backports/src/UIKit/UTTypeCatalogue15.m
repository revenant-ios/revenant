#include "../setup.h"
#include "../revenant_impl.h"
#import "RevenantUTType.h"

UTType *BACKPORT_IMPL(UTTypeMakefile);

REVENANT_SETUP(start, revenant_uttype_catalog_15)
{
    BACKPORT_IMPL(UTTypeMakefile) = [UTType typeWithIdentifier:@"public.make-source"];

    revenant_uttype_catalogue_add(@[BACKPORT_IMPL(UTTypeMakefile)]);
}
