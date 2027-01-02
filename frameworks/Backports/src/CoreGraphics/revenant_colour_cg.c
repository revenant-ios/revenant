#include "revenant_colour_cg.h"

CFDataRef CGColorSpaceCopyICCProfile(CGColorSpaceRef space);

revenant_profile *revenant_profile_of_space(CGColorSpaceRef space)
{
    if (!space)
        return NULL;
    CFDataRef data = CGColorSpaceCopyICCProfile(space);
    if (!data)
        return NULL;
    revenant_profile *profile = revenant_profile_parse(CFDataGetBytePtr(data), (size_t)CFDataGetLength(data));
    CFRelease(data);
    return profile;
}

bool revenant_spaces_same(CGColorSpaceRef first, CGColorSpaceRef second)
{
    if (first == second)
        return true;
    CFDataRef firstData = first ? CGColorSpaceCopyICCProfile(first) : NULL;
    CFDataRef secondData = second ? CGColorSpaceCopyICCProfile(second) : NULL;
    bool same = firstData && secondData && CFEqual(firstData, secondData);
    if (firstData)
        CFRelease(firstData);
    if (secondData)
        CFRelease(secondData);
    return same;
}

revenant_transform *revenant_transform_between(CGColorSpaceRef source, CGColorSpaceRef destination)
{
    if (revenant_spaces_same(source, destination))
        return NULL;
    revenant_profile *from = revenant_profile_of_space(source);
    revenant_profile *to = revenant_profile_of_space(destination);
    revenant_transform *transform = from && to ? revenant_transform_create(from, to) : NULL;
    revenant_profile_free(from);
    revenant_profile_free(to);
    return transform;
}
