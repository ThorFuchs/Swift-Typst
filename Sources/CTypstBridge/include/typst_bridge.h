#ifndef SWIFT_TYPST_BRIDGE_H
#define SWIFT_TYPST_BRIDGE_H
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

typedef struct SwiftTypstResult SwiftTypstResult;
typedef struct SwiftTypstFontSet SwiftTypstFontSet;
typedef struct SwiftTypstCancellation SwiftTypstCancellation;
typedef struct SwiftTypstSession SwiftTypstSession;

/* Buffers are borrowed for the call. The result and its buffers are Rust-owned. */
SwiftTypstResult *swift_typst_compile(
    const uint8_t *request, size_t request_len,
    const uint8_t *blob, size_t blob_len
);
/* Like swift_typst_compile. font_set and cancellation may be null; non-null
   handles must stay alive until the call returns. */
SwiftTypstResult *swift_typst_compile_with(
    const uint8_t *request, size_t request_len,
    const uint8_t *blob, size_t blob_len,
    const SwiftTypstFontSet *font_set,
    const SwiftTypstCancellation *cancellation
);
const uint8_t *swift_typst_pdf_data(const SwiftTypstResult *result);
size_t swift_typst_pdf_length(const SwiftTypstResult *result);
const uint8_t *swift_typst_metadata_data(const SwiftTypstResult *result);
size_t swift_typst_metadata_length(const SwiftTypstResult *result);
void swift_typst_result_free(SwiftTypstResult *result);

/* Parses font files once; the bytes are copied. Returns null when a file has
   no readable face and stores its index in failed_index (if non-null). */
SwiftTypstFontSet *swift_typst_font_set_create(
    const uint8_t *const *fonts, const size_t *lengths, size_t count,
    size_t *failed_index
);
size_t swift_typst_font_set_face_count(const SwiftTypstFontSet *font_set);
size_t swift_typst_font_set_byte_count(const SwiftTypstFontSet *font_set);
/* Writes the set's 32-byte SHA-256 identity. */
void swift_typst_font_set_digest(const SwiftTypstFontSet *font_set, uint8_t *output);
void swift_typst_font_set_free(SwiftTypstFontSet *font_set);

SwiftTypstCancellation *swift_typst_cancellation_create(void);
void swift_typst_cancellation_cancel(const SwiftTypstCancellation *cancellation);
bool swift_typst_cancellation_is_cancelled(const SwiftTypstCancellation *cancellation);
void swift_typst_cancellation_free(SwiftTypstCancellation *cancellation);

/* Editing sessions keep one world, incrementally updated sources and the last
   layout. All results are SwiftTypstResult values whose metadata holds JSON;
   offsets are UTF-8 byte offsets. A session may be used from several threads. */
/* Takes the same request and blob as swift_typst_compile. On a configuration
   error returns null and stores a result describing it in error (if non-null). */
SwiftTypstSession *swift_typst_session_create(
    const uint8_t *request, size_t request_len,
    const uint8_t *blob, size_t blob_len,
    const SwiftTypstFontSet *font_set,
    SwiftTypstResult **error
);
/* Applies a JSON array of updates atomically; blob (may be null) holds the
   bytes referenced by setFile updates. */
SwiftTypstResult *swift_typst_session_update(
    const SwiftTypstSession *session,
    const uint8_t *request, size_t request_len,
    const uint8_t *blob, size_t blob_len
);
/* options may be null when options_len is 0; cancellation may be null. */
SwiftTypstResult *swift_typst_session_compile(
    const SwiftTypstSession *session,
    const uint8_t *options, size_t options_len,
    const SwiftTypstCancellation *cancellation
);
SwiftTypstResult *swift_typst_session_query(
    const SwiftTypstSession *session,
    const uint8_t *request, size_t request_len
);
void swift_typst_session_free(SwiftTypstSession *session);
/* Unpacks a package archive (.tar.gz) in memory. request is JSON
   ({"spec": "@preview/name:1.0.0", "limits": {...}}); the result's data holds
   the files and its metadata lists them as ranges. No file or network access. */
SwiftTypstResult *swift_typst_package_unpack(
    const uint8_t *request, size_t request_len,
    const uint8_t *archive, size_t archive_len
);
#endif
