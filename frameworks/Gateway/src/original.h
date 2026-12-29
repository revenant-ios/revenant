#ifndef REVENANT_GATEWAY_ORIGINAL_H
#define REVENANT_GATEWAY_ORIGINAL_H

#include "support.h"

struct file open_original(const char *path);
void restore_data(struct file original, uint8_t *copy);

#endif
