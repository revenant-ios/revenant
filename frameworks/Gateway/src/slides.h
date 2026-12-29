#ifndef REVENANT_GATEWAY_SLIDES_H
#define REVENANT_GATEWAY_SLIDES_H

#include "format.h"
#include "support.h"

enum { SLIDE_WORDS = PAGE_BYTES / 4, SLIDE_ENTRY = SLIDE_WORDS / 8 };

uint8_t *read_slides(const struct cache_slide *slide, uint64_t size, uint64_t pages);

#endif
