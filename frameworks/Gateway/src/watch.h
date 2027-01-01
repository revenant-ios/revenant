#ifndef REVENANT_GATEWAY_WATCH_H
#define REVENANT_GATEWAY_WATCH_H

void watch_folders(const char *root, void (*visit)(char *folder, const void *context), const void *context) __attribute__((noreturn));

#endif
