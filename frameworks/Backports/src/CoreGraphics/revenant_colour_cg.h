#ifndef REVENANT_COLOUR_CG_H
#define REVENANT_COLOUR_CG_H

#include <CoreGraphics/CoreGraphics.h>
#include <stdbool.h>
#include "revenant_colour.h"

revenant_profile *revenant_profile_of_space(CGColorSpaceRef space);
bool revenant_spaces_same(CGColorSpaceRef first, CGColorSpaceRef second);
revenant_transform *revenant_transform_between(CGColorSpaceRef source, CGColorSpaceRef destination);

#endif
