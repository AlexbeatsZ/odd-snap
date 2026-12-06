/* SPDX-License-Identifier: GPL-3.0-or-later
   Footer handling preserves the existing OddSnap-derived behavior; matching/storage are rewritten.
   Original project: https://github.com/jasperdevs/odd-snap (GPL v3).
   LongSnapLite streaming stitcher. KMP/Z string matching on viewport row fingerprints;
   full RGB comparisons validate matches. Never hashes or recopies accumulated output. */
#include "longsnap-core.h"
#include <stdlib.h>
#include <string.h>
#include <limits.h>

typedef struct { uint8_t *pixels; int rows; } Segment;
typedef struct {
    int width, height, row_bytes, limit, output_height, count, capacity;
    uint8_t *previous;
    uint64_t *previous_hashes, *hashes, *sequence;
    int *z, *changes;
    Segment *segments;
} Stitcher;

static int minimum(int a, int b) { return a < b ? a : b; }
static uint64_t row_hash(const uint8_t *p, int width, int margin) {
    uint64_t hash = UINT64_C(14695981039346656037);
    /* Sample at most 160 pixels per row. Every proposed overlap is then checked in full. */
    int step = (width - margin * 2) / 160;
    if (step < 1) step = 1;
    for (int x = margin; x < width - margin; x += step) {
        for (int c = 0; c < 3; ++c) { hash ^= p[x * 4 + c]; hash *= UINT64_C(1099511628211); }
    }
    return hash;
}
static int equal_row(const uint8_t *a, const uint8_t *b, int width, int margin) {
    for (int x = margin; x < width - margin; ++x)
        if (a[x * 4] != b[x * 4] || a[x * 4 + 1] != b[x * 4 + 1] || a[x * 4 + 2] != b[x * 4 + 2]) return 0;
    return 1;
}
static int append_segment(Stitcher *s, const uint8_t *pixels, int stride, int rows) {
    if (rows <= 0) return 1;
    if (s->count == s->capacity) {
        int capacity = s->capacity ? s->capacity * 2 : 16;
        Segment *segments = (Segment *)realloc(s->segments, (size_t)capacity * sizeof(Segment));
        if (!segments) return 0;
        s->segments = segments; s->capacity = capacity;
    }
    uint8_t *copy = (uint8_t *)malloc((size_t)rows * s->row_bytes);
    if (!copy) return 0;
    for (int y = 0; y < rows; ++y) memcpy(copy + (size_t)y * s->row_bytes, pixels + (size_t)y * stride, s->row_bytes);
    s->segments[s->count++] = (Segment){copy, rows};
    s->output_height += rows;
    return 1;
}
static void trim_end(Stitcher *s, int rows) {
    while (rows > 0 && s->count > 0) {
        Segment *last = &s->segments[s->count - 1];
        int remove = minimum(rows, last->rows);
        last->rows -= remove; rows -= remove; s->output_height -= remove;
        if (!last->rows) { free(last->pixels); --s->count; }
        else {
            uint8_t *smaller = (uint8_t *)realloc(last->pixels, (size_t)last->rows * s->row_bytes);
            if (smaller) last->pixels = smaller;
        }
    }
}
LS_API void *ls_create(int width, int height, int max_height, uint64_t max_bytes) {
    if (width < 8 || height < 8 || width > 32768 || height > 32768 || max_height < 1) return NULL;
    uint64_t row_bytes = (uint64_t)width * 4;
    uint64_t byte_limit = max_bytes / row_bytes;
    if (byte_limit < 1 || row_bytes * (uint64_t)height > max_bytes) return NULL;
    Stitcher *s = (Stitcher *)calloc(1, sizeof(Stitcher));
    if (!s) return NULL;
    s->width = width; s->height = height; s->row_bytes = (int)row_bytes;
    s->limit = minimum(max_height, (int)(byte_limit > INT_MAX ? INT_MAX : byte_limit));
    s->previous = (uint8_t *)malloc((size_t)height * s->row_bytes);
    s->previous_hashes = (uint64_t *)malloc((size_t)height * sizeof(uint64_t));
    s->hashes = (uint64_t *)malloc((size_t)height * sizeof(uint64_t));
    s->sequence = (uint64_t *)malloc(((size_t)height * 2 + 1) * sizeof(uint64_t));
    s->changes = (int *)malloc((size_t)height * sizeof(int));
    s->z = (int *)malloc(((size_t)height * 2 + 1) * sizeof(int));
    if (!s->previous || !s->previous_hashes || !s->hashes || !s->sequence || !s->z || !s->changes) { ls_destroy(s); return NULL; }
    return s;
}
LS_API int ls_append(void *context, const uint8_t *pixels, int stride) {
    Stitcher *s = (Stitcher *)context;
    if (!s || !pixels || stride < s->row_bytes) return -2;
    if (s->output_height >= s->limit) return 2;
    int h = s->height, margin = minimum(s->width / 20, 50);
    for (int y = 0; y < h; ++y) s->hashes[y] = row_hash(pixels + (size_t)y * stride, s->width, margin);
    if (!s->output_height) {
        if (!append_segment(s, pixels, stride, minimum(h, s->limit))) return -3;
    } else {
        int identical = 1;
        for (int y = 0; y < h; ++y) {
            if (s->previous_hashes[y] != s->hashes[y] ||
                !equal_row(s->previous + (size_t)y * s->row_bytes, pixels + (size_t)y * stride, s->width, 0)) { identical = 0; break; }
        }
        if (identical) return 0;
        /* A footer remains at the same screen coordinates while content scrolls. Remove
           the old copy only after a verified match. An unsuccessful frame changes no state. */
        int footer = 0;
        while (footer < h / 3) {
            int y = h - footer - 1;
            if (s->previous_hashes[y] != s->hashes[y] ||
                !equal_row(s->previous + (size_t)y * s->row_bytes, pixels + (size_t)y * stride, s->width, margin)) break;
            ++footer;
        }
        int previous_end = h - footer - 1, pattern_length = previous_end + 1;
        int length = pattern_length + 1 + h;
        for (int y = 0; y < pattern_length; ++y) s->sequence[y] = s->previous_hashes[previous_end - y];
        s->sequence[pattern_length] = 0;
        for (int y = 0; y < h; ++y) s->sequence[pattern_length + 1 + y] = s->hashes[h - 1 - y];
        memset(s->z, 0, (size_t)length * sizeof(int));
        for (int i = 1, left = 0, right = 0; i < length; ++i) {
            if (i <= right) s->z[i] = minimum(right - i + 1, s->z[i - left]);
            while (i + s->z[i] < length && s->z[i] < pattern_length &&
                   i + s->z[i] != pattern_length && s->sequence[s->z[i]] == s->sequence[i + s->z[i]]) ++s->z[i];
            if (i + s->z[i] - 1 > right) { left = i; right = i + s->z[i] - 1; }
        }
        int min_rows = minimum(30, h / 8); if (min_rows < 3) min_rows = 3;
        s->changes[0] = 0;
        for (int y = 1; y < h; ++y) s->changes[y] = s->changes[y - 1] + (s->hashes[y] != s->hashes[y - 1]);
        int best = 0, best_end = -1, ambiguous = 0;
        for (int end = 0; end < previous_end; ++end) {
            int run = s->z[pattern_length + 1 + h - 1 - end];
            if (run < min_rows || run < best) continue;
            /* Blank and repeated flat rows cannot establish a displacement. */
            if (s->changes[end] - s->changes[end - run + 1] < 3) continue;
            if (run > best) { best = run; best_end = end; ambiguous = 0; }
            else if (run == best) ambiguous = 1;
        }
        if (best_end < 0 || ambiguous) return -1;
        for (int n = 0; n < best; ++n)
            if (!equal_row(s->previous + (size_t)(previous_end - n) * s->row_bytes,
                           pixels + (size_t)(best_end - n) * stride, s->width, margin)) return -1;
        int source_y = best_end + 1;
        int add_rows = minimum(h - source_y, s->limit - (s->output_height - footer));
        /* Allocate before trimming so allocation failure leaves the result intact. */
        if (!append_segment(s, pixels + (size_t)source_y * stride, stride, add_rows)) return -3;
        Segment new_segment = s->segments[--s->count];
        s->output_height -= new_segment.rows;
        trim_end(s, footer);
        s->segments[s->count++] = new_segment;
        s->output_height += new_segment.rows;
    }
    for (int y = 0; y < h; ++y) memcpy(s->previous + (size_t)y * s->row_bytes, pixels + (size_t)y * stride, s->row_bytes);
    memcpy(s->previous_hashes, s->hashes, (size_t)h * sizeof(uint64_t));
    return s->output_height >= s->limit ? 2 : 1;
}
LS_API int ls_height(void *context) { return context ? ((Stitcher *)context)->output_height : 0; }
LS_API uint64_t ls_stored_bytes(void *context) {
    Stitcher *s = (Stitcher *)context;
    return s ? (uint64_t)s->output_height * s->row_bytes : 0;
}
LS_API int ls_copy(void *context, uint8_t *pixels, int stride) {
    Stitcher *s = (Stitcher *)context;
    if (!s || !pixels || stride < s->row_bytes) return 0;
    int y = 0;
    for (int i = 0; i < s->count; ++i)
        for (int n = 0; n < s->segments[i].rows; ++n, ++y)
            memcpy(pixels + (size_t)y * stride, s->segments[i].pixels + (size_t)n * s->row_bytes, s->row_bytes);
    return 1;
}
LS_API void ls_destroy(void *context) {
    Stitcher *s = (Stitcher *)context;
    if (!s) return;
    for (int i = 0; i < s->count; ++i) free(s->segments[i].pixels);
    free(s->segments); free(s->previous); free(s->previous_hashes); free(s->hashes); free(s->sequence); free(s->z); free(s->changes); free(s);
}
