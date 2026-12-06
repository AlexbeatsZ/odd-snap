#ifndef LONGSNAP_CORE_H
#define LONGSNAP_CORE_H
#include <stdint.h>
#include <stddef.h>
#if defined(_WIN32)
#define LS_API __declspec(dllexport)
#else
#define LS_API __attribute__((visibility("default")))
#endif
#ifdef __cplusplus
extern "C" {
#endif
/* Input/output: top-down four-byte pixels; byte order is preserved. Alpha ignored for matching.
   A context is serial, owned by one capture worker. Caller retains ownership of input pixels. */
LS_API void *ls_create(int width, int frame_height, int max_height, uint64_t max_bytes);
/* 1 appended, 0 duplicate, 2 limit reached, -1 no reliable overlap, -2 invalid, -3 allocation failure */
LS_API int ls_append(void *context, const uint8_t *pixels, int stride);
LS_API int ls_height(void *context);
LS_API uint64_t ls_stored_bytes(void *context);
LS_API int ls_copy(void *context, uint8_t *pixels, int stride);
LS_API void ls_destroy(void *context);
#ifdef __cplusplus
}
#endif
#endif
