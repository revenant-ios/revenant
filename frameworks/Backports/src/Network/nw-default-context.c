#include <stdbool.h>
#include <stddef.h>

extern void *nw_content_context_create(const char *context_identifier);
extern void nw_content_context_set_is_final(void *context, bool is_final);

#define EXPORTED __attribute__((visibility("default")))

EXPORTED void *_nw_content_context_default_message = NULL;
EXPORTED void *_nw_content_context_final_send = NULL;
EXPORTED void *_nw_content_context_default_stream = NULL;

__attribute__((constructor)) static void revenant_nw_default_contexts_init(void)
{
    _nw_content_context_default_message = nw_content_context_create("Default Message");
    _nw_content_context_final_send = nw_content_context_create("Final Message");
    nw_content_context_set_is_final(_nw_content_context_final_send, true);
    _nw_content_context_default_stream = nw_content_context_create("Default Stream");
    nw_content_context_set_is_final(_nw_content_context_default_stream, true);
}
