//! Internal Swift-Typst C bridge. All returned storage remains Rust-owned.
mod fixes;
mod fonts;
mod package;
mod session;
mod sha256;
mod world;

use serde::{Deserialize, Serialize};
use std::{collections::BTreeMap, num::NonZeroUsize, panic::{AssertUnwindSafe, catch_unwind}, slice, sync::atomic::{AtomicBool, Ordering}};
use typst::{
    WorldExt, diag::{Severity, SourceDiagnostic},
    foundations::{Datetime, Label, Selector, Smart},
    introspection::{Introspector as _, MetadataElem}, layout::PageRanges, syntax::DiagSpan, utils::PicoStr,
};
use typst_layout::PagedDocument;
use typst_pdf::{PdfOptions, PdfStandard, PdfStandards, Timestamp};
use fonts::FontSet;
use world::MemoryWorld;

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct Request {
    main: String,
    files: Vec<FileEntry>,
    fonts: Vec<BufferRange>,
    bundled_fonts: bool,
    inputs: BTreeMap<String, String>,
    clock_unix_seconds: Option<i64>,
    local_offset_seconds: i32,
    pdf: PDFOptions,
    /// Memoization generations kept after this call; `None` keeps everything.
    #[serde(default)]
    cache_retention: Option<usize>,
    /// Labels whose elements' positions are reported after layout.
    #[serde(default)]
    labels: Vec<String>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct FileEntry {
    path: String,
    package: Option<String>,
    offset: usize,
    length: usize,
}

#[derive(Deserialize)]
struct BufferRange { offset: usize, length: usize }

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
#[derive(Default)]
struct PDFOptions {
    standards: Vec<String>,
    tagged: bool,
    page_ranges: Option<Vec<PageRange>>,
    creation_timestamp: Option<i64>,
    /// "auto" (default), "none" or "custom" (uses `creator`).
    #[serde(default)]
    creator_mode: Option<String>,
    #[serde(default)]
    creator: Option<String>,
    #[serde(default)]
    ident: Option<String>,
}

#[derive(Deserialize)]
struct PageRange { start: Option<usize>, end: Option<usize> }

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct Diagnostic {
    severity: &'static str,
    message: String,
    path: Option<String>,
    start: Option<usize>,
    end: Option<usize>,
    hints: Vec<DiagnosticNote>,
    trace: Vec<DiagnosticNote>,
}

#[derive(Serialize)]
struct DiagnosticNote {
    message: String,
    path: Option<String>,
    start: Option<usize>,
    end: Option<usize>,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct Metadata {
    status: &'static str,
    message: Option<String>,
    diagnostics: Vec<Diagnostic>,
    page_count: usize,
    document_page_count: usize,
    positions: Vec<LabelPosition>,
}

#[derive(Serialize)]
struct LabelPosition {
    label: String,
    page: usize,
    x: f64,
    y: f64,
    value: Option<serde_json::Value>,
}

pub struct CompileResult { pdf: Vec<u8>, metadata: Vec<u8> }

fn result(status: &'static str, message: Option<String>, diagnostics: Vec<Diagnostic>, pdf: Vec<u8>, page_count: usize, document_page_count: usize) -> CompileResult {
    finished(status, message, diagnostics, pdf, page_count, document_page_count, vec![])
}

fn finished(status: &'static str, message: Option<String>, diagnostics: Vec<Diagnostic>, pdf: Vec<u8>, page_count: usize, document_page_count: usize, positions: Vec<LabelPosition>) -> CompileResult {
    let metadata = Metadata { status, message, diagnostics, page_count, document_page_count, positions };
    CompileResult { pdf, metadata: serde_json::to_vec(&metadata).unwrap_or_else(|_| b"{\"status\":\"bridgeError\"}".to_vec()) }
}

fn configuration_error(message: impl Into<String>) -> CompileResult {
    result("invalidRequest", Some(message.into()), vec![], vec![], 0, 0)
}

fn cancelled() -> CompileResult {
    result("cancelled", Some("Compilation was cancelled".into()), vec![], vec![], 0, 0)
}

fn pdf_standard(value: &str) -> Option<PdfStandard> {
    Some(match value {
        "1.4" => PdfStandard::V_1_4, "1.5" => PdfStandard::V_1_5,
        "1.6" => PdfStandard::V_1_6, "1.7" => PdfStandard::V_1_7,
        "2.0" => PdfStandard::V_2_0, "a-1b" => PdfStandard::A_1b,
        "a-1a" => PdfStandard::A_1a, "a-2b" => PdfStandard::A_2b,
        "a-2u" => PdfStandard::A_2u, "a-2a" => PdfStandard::A_2a,
        "a-3b" => PdfStandard::A_3b, "a-3u" => PdfStandard::A_3u,
        "a-3a" => PdfStandard::A_3a, "a-4" => PdfStandard::A_4,
        "a-4f" => PdfStandard::A_4f, "a-4e" => PdfStandard::A_4e,
        "ua-1" => PdfStandard::Ua_1, _ => return None,
    })
}

fn pdf_options(input: &PDFOptions) -> Result<PdfOptions, String> {
    let standards: Vec<_> = input.standards.iter().map(|s| pdf_standard(s).ok_or_else(|| format!("unknown PDF standard: {s}"))).collect::<Result<_, _>>()?;
    let standards = PdfStandards::new(&standards).map_err(|e| e.message().to_string())?;
    let page_ranges = input.page_ranges.as_ref().map(|ranges| {
        if ranges.is_empty() { return Err("page ranges must not be empty".to_string()); }
        let mut parsed = Vec::with_capacity(ranges.len());
        for range in ranges {
            let start = range.start.map(|n| NonZeroUsize::new(n).ok_or("page numbers start at 1")).transpose()?;
            let end = range.end.map(|n| NonZeroUsize::new(n).ok_or("page numbers start at 1")).transpose()?;
            if start.is_none() && end.is_none() { return Err("page range needs at least one bound".to_string()); }
            if matches!((start, end), (Some(a), Some(b)) if a > b) { return Err("page range start exceeds end".to_string()); }
            parsed.push(start..=end);
        }
        Ok(PageRanges::new(parsed))
    }).transpose()?;
    let timestamp = input.creation_timestamp.map(|seconds| {
        let dt = time::OffsetDateTime::from_unix_timestamp(seconds).map_err(|_| "invalid PDF creation timestamp")?;
        let typst_dt = Datetime::from_ymd_hms(dt.year(), dt.month() as u8, dt.day(), dt.hour(), dt.minute(), dt.second()).ok_or("invalid PDF creation timestamp")?;
        Ok::<_, &str>(Timestamp::new_utc(typst_dt))
    }).transpose().map_err(str::to_string)?;
    let creator = match (input.creator_mode.as_deref().unwrap_or("auto"), &input.creator) {
        ("auto", None) => Smart::Auto,
        ("none", None) => Smart::Custom(None),
        ("custom", Some(value)) => Smart::Custom(Some(value.clone())),
        _ => return Err("invalid PDF creator setting".into()),
    };
    let ident = match &input.ident {
        None => Smart::Auto,
        Some(value) if value.is_empty() => return Err("PDF identifier must not be empty".into()),
        Some(value) => Smart::Custom(value.clone()),
    };
    Ok(PdfOptions { standards, tagged: input.tagged, page_ranges, timestamp, creator, ident, pretty: false })
}

fn diagnostic(world: &MemoryWorld, item: &SourceDiagnostic) -> Diagnostic {
    let id = item.span.id();
    let range = world.range(item.span);
    Diagnostic {
        severity: match item.severity { Severity::Error => "error", Severity::Warning => "warning" },
        message: item.message.to_string(),
        path: id.map(world::display_id),
        start: range.as_ref().map(|r| r.start),
        end: range.as_ref().map(|r| r.end),
        hints: item.hints.iter().map(|h| note(world, h.v.to_string(), h.span)).collect(),
        trace: item.trace.iter().map(|t| note(world, t.v.to_string(), t.span.into())).collect(),
    }
}

fn note(world: &MemoryWorld, message: String, span: DiagSpan) -> DiagnosticNote {
    let range = world.range(span);
    DiagnosticNote {
        message,
        path: span.id().map(world::display_id),
        start: range.as_ref().map(|r| r.start),
        end: range.as_ref().map(|r| r.end),
    }
}

fn labels(names: &[String]) -> Result<Vec<(String, Label)>, String> {
    names.iter().map(|name| {
        let valid = !name.is_empty() && name.len() <= 256
            && name.chars().all(|c| c.is_alphanumeric() || matches!(c, '_' | '-' | '.' | ':'));
        let label = valid.then(|| Label::new(PicoStr::intern(name))).flatten();
        label.map(|l| (name.clone(), l)).ok_or_else(|| format!("invalid label: {name:?}"))
    }).collect()
}

fn positions(document: &PagedDocument, labels: &[(String, Label)]) -> Vec<LabelPosition> {
    let introspector = document.introspector().as_ref();
    let mut output = Vec::new();
    for (name, label) in labels {
        for element in introspector.query(&Selector::Label(*label)).iter() {
            let Some(position) = element.location().and_then(|loc| introspector.position(loc)) else { continue };
            let value = element.to_packed::<MetadataElem>().and_then(|m| serde_json::to_value(&m.value).ok());
            output.push(LabelPosition {
                label: name.clone(),
                page: position.page.get(),
                x: position.point.x.to_pt(),
                y: position.point.y.to_pt(),
                value,
            });
        }
    }
    output
}

fn is_cancelled(token: Option<&Cancellation>) -> bool {
    token.is_some_and(|t| t.0.load(Ordering::Acquire))
}

fn compile(request: &[u8], blob: &[u8], font_set: Option<&FontSet>, token: Option<&Cancellation>) -> CompileResult {
    let request: Request = match serde_json::from_slice(request) {
        Ok(value) => value, Err(error) => return configuration_error(error.to_string())
    };
    let output = run(&request, blob, font_set, token);
    // Bound the process-wide memoization cache, as typst-cli does after each
    // compilation. Entries unused for `n` calls are dropped.
    if let Some(retention) = request.cache_retention { typst::comemo::evict(retention); }
    output
}

fn run(request: &Request, blob: &[u8], font_set: Option<&FontSet>, token: Option<&Cancellation>) -> CompileResult {
    let options = match pdf_options(&request.pdf) { Ok(value) => value, Err(message) => return configuration_error(message) };
    let labels = match labels(&request.labels) { Ok(value) => value, Err(message) => return configuration_error(message) };
    let world = match MemoryWorld::new(request, blob, font_set) { Ok(value) => value, Err(message) => return configuration_error(message) };
    compile_world(&world, &options, &labels, true, token).0
}

/// Compiles a world and, when `export` is set, exports the PDF. Returns the
/// laid-out document whenever layout succeeded, even if export failed or the
/// compile was cancelled afterwards, so IDE queries can use it.
fn compile_world(
    world: &MemoryWorld, options: &PdfOptions, labels: &[(String, Label)], export: bool,
    token: Option<&Cancellation>,
) -> (CompileResult, Option<PagedDocument>) {
    let world = &world.with_fresh_probe();
    let (output, document) = compile_probed(world, options, labels, export, token);
    (with_missing_packages(output, world.missing_packages()), document)
}

/// Adds `missingPackages` to a result's metadata when packages are missing.
fn with_missing_packages(mut output: CompileResult, missing: Vec<String>) -> CompileResult {
    if missing.is_empty() { return output; }
    if let Ok(serde_json::Value::Object(mut metadata)) = serde_json::from_slice(&output.metadata) {
        metadata.insert("missingPackages".into(), missing.into());
        if let Ok(bytes) = serde_json::to_vec(&metadata) { output.metadata = bytes; }
    }
    output
}

fn compile_probed(
    world: &MemoryWorld, options: &PdfOptions, labels: &[(String, Label)], export: bool,
    token: Option<&Cancellation>,
) -> (CompileResult, Option<PagedDocument>) {
    if is_cancelled(token) { return (cancelled(), None); }
    let compiled = typst::compile::<PagedDocument>(world);
    let mut diagnostics: Vec<_> = compiled.warnings.iter().map(|d| diagnostic(world, d)).collect();
    let document = match compiled.output {
        Ok(doc) => doc,
        Err(errors) => {
            diagnostics.extend(errors.iter().map(|d| diagnostic(world, d)));
            return (result("compilationFailed", None, diagnostics, vec![], 0, 0), None);
        }
    };
    // Layout is not interruptible; the token is honoured between phases.
    if is_cancelled(token) { return (cancelled(), Some(document)); }
    let total = document.pages().len();
    let selected = (0..total).filter(|&i| options.page_ranges.as_ref().is_none_or(|ranges| ranges.includes_page_index(i))).count();
    let positions = positions(&document, labels);
    if !export {
        return (finished("ok", None, diagnostics, vec![], 0, total, positions), Some(document));
    }
    let output = match typst_pdf::pdf(&document, options) {
        Ok(_) if is_cancelled(token) => cancelled(),
        Ok(pdf) => finished("ok", None, diagnostics, pdf, selected, total, positions),
        Err(errors) => {
            diagnostics.extend(errors.iter().map(|d| diagnostic(world, d)));
            result("exportFailed", None, diagnostics, vec![], 0, total)
        }
    };
    (output, Some(document))
}

/// A cooperative cancellation flag shared between Swift and a running compile.
pub struct Cancellation(AtomicBool);

/// Runs `f` on a stack that is large enough for deeply nested input.
///
/// Typst recurses over syntax trees, content and SVG images with depth limits
/// that assume the 8 MiB stack of a main thread. Threads of Swift concurrency
/// and GCD have 512 KiB on Apple platforms, where such input would overflow
/// the stack. That aborts the whole process and can't be caught. Only the pages
/// that are used take memory, and they are released when the call returns. The
/// call stays on its thread, so it keeps its priority.
///
/// The value also has to be dropped inside `f` if it can be deeply nested.
fn on_large_stack<T>(f: impl FnOnce() -> T) -> T {
    // The host sets the stack size of WebAssembly, and stacker can't change it.
    #[cfg(target_family = "wasm")]
    return f();
    #[cfg(not(target_family = "wasm"))]
    stacker::maybe_grow(LARGE_STACK / 2, LARGE_STACK, f)
}

#[cfg(not(target_family = "wasm"))]
const LARGE_STACK: usize = 64 << 20;

fn guarded(f: impl FnOnce() -> CompileResult) -> *mut CompileResult {
    let outcome = catch_unwind(AssertUnwindSafe(|| on_large_stack(f)))
        .unwrap_or_else(|_| result("bridgeError", Some("Typst panicked".into()), vec![], vec![], 0, 0));
    Box::into_raw(Box::new(outcome))
}

/// Pointers must reference readable memory of the given lengths for the duration of the call.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn swift_typst_compile(request: *const u8, request_len: usize, blob: *const u8, blob_len: usize) -> *mut CompileResult {
    unsafe { swift_typst_compile_with(request, request_len, blob, blob_len, std::ptr::null(), std::ptr::null()) }
}

/// Like `swift_typst_compile`, with an optional font set and cancellation
/// token. Both handles may be null and must stay alive for the call.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn swift_typst_compile_with(
    request: *const u8, request_len: usize, blob: *const u8, blob_len: usize,
    font_set: *const FontSet, cancellation: *const Cancellation,
) -> *mut CompileResult {
    if request.is_null() || blob.is_null() || request_len > isize::MAX as usize || blob_len > isize::MAX as usize { return std::ptr::null_mut(); }
    guarded(|| {
        // SAFETY: The caller promises valid buffers and live handles; both sizes were bounded.
        let (request, blob) = unsafe { (slice::from_raw_parts(request, request_len), slice::from_raw_parts(blob, blob_len)) };
        compile(request, blob, unsafe { font_set.as_ref() }, unsafe { cancellation.as_ref() })
    })
}

/// Parses `count` font files once. Returns null if a file has no readable
/// face and then stores its index in `failed_index` (when non-null).
#[unsafe(no_mangle)]
pub unsafe extern "C" fn swift_typst_font_set_create(fonts: *const *const u8, lengths: *const usize, count: usize, failed_index: *mut usize) -> *mut FontSet {
    if count > 0 && (fonts.is_null() || lengths.is_null()) { return std::ptr::null_mut(); }
    let outcome = catch_unwind(|| {
        // SAFETY: The caller promises `count` valid pointers and lengths.
        let (pointers, lengths) = if count == 0 { (&[][..], &[][..]) } else { unsafe { (slice::from_raw_parts(fonts, count), slice::from_raw_parts(lengths, count)) } };
        if pointers.iter().zip(lengths).any(|(p, &n)| p.is_null() || n > isize::MAX as usize) { return Err(usize::MAX); }
        FontSet::new(pointers.iter().zip(lengths).map(|(&p, &n)| unsafe { slice::from_raw_parts(p, n) }))
    }).unwrap_or(Err(usize::MAX));
    match outcome {
        Ok(set) => Box::into_raw(Box::new(set)),
        Err(index) => {
            if !failed_index.is_null() { unsafe { *failed_index = index; } }
            std::ptr::null_mut()
        }
    }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn swift_typst_font_set_face_count(set: *const FontSet) -> usize { unsafe { (*set).face_count() } }
#[unsafe(no_mangle)]
pub unsafe extern "C" fn swift_typst_font_set_byte_count(set: *const FontSet) -> usize { unsafe { (*set).byte_len() } }
/// Writes the set's 32-byte SHA-256 identity to `output`.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn swift_typst_font_set_digest(set: *const FontSet, output: *mut u8) {
    unsafe { std::ptr::copy_nonoverlapping((*set).digest().as_ptr(), output, 32) }
}
/// The handle must have been returned by swift_typst_font_set_create and be freed exactly once.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn swift_typst_font_set_free(set: *mut FontSet) {
    if !set.is_null() { drop(unsafe { Box::from_raw(set) }); }
}

#[unsafe(no_mangle)]
pub extern "C" fn swift_typst_cancellation_create() -> *mut Cancellation {
    Box::into_raw(Box::new(Cancellation(AtomicBool::new(false))))
}
#[unsafe(no_mangle)]
pub unsafe extern "C" fn swift_typst_cancellation_cancel(token: *const Cancellation) {
    unsafe { (*token).0.store(true, Ordering::Release) }
}
#[unsafe(no_mangle)]
pub unsafe extern "C" fn swift_typst_cancellation_is_cancelled(token: *const Cancellation) -> bool {
    unsafe { (*token).0.load(Ordering::Acquire) }
}
/// The handle must have been returned by swift_typst_cancellation_create and be freed exactly once.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn swift_typst_cancellation_free(token: *mut Cancellation) {
    if !token.is_null() { drop(unsafe { Box::from_raw(token) }); }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn swift_typst_pdf_data(result: *const CompileResult) -> *const u8 { unsafe { (*result).pdf.as_ptr() } }
#[unsafe(no_mangle)]
pub unsafe extern "C" fn swift_typst_pdf_length(result: *const CompileResult) -> usize { unsafe { (*result).pdf.len() } }
#[unsafe(no_mangle)]
pub unsafe extern "C" fn swift_typst_metadata_data(result: *const CompileResult) -> *const u8 { unsafe { (*result).metadata.as_ptr() } }
#[unsafe(no_mangle)]
pub unsafe extern "C" fn swift_typst_metadata_length(result: *const CompileResult) -> usize { unsafe { (*result).metadata.len() } }
/// The handle must have been returned by swift_typst_compile and be freed exactly once.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn swift_typst_result_free(result: *mut CompileResult) {
    if !result.is_null() { drop(unsafe { Box::from_raw(result) }); }
}

/// Creates an editing session from a compile request (same JSON and blob
/// layout as `swift_typst_compile`). Returns null and stores a configuration
/// result in `error` (when non-null) if the request is invalid.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn swift_typst_session_create(
    request: *const u8, request_len: usize, blob: *const u8, blob_len: usize,
    font_set: *const FontSet, error: *mut *mut CompileResult,
) -> *mut session::Session {
    if request.is_null() || blob.is_null() || request_len > isize::MAX as usize || blob_len > isize::MAX as usize { return std::ptr::null_mut(); }
    let outcome = catch_unwind(AssertUnwindSafe(|| on_large_stack(|| {
        // SAFETY: The caller promises valid buffers and a live font set.
        let (request, blob) = unsafe { (slice::from_raw_parts(request, request_len), slice::from_raw_parts(blob, blob_len)) };
        session::Session::new(request, blob, unsafe { font_set.as_ref() })
    }))).unwrap_or_else(|_| Err("Typst panicked".into()));
    match outcome {
        Ok(session) => Box::into_raw(Box::new(session)),
        Err(message) => {
            if !error.is_null() { unsafe { *error = Box::into_raw(Box::new(configuration_error(message))) }; }
            std::ptr::null_mut()
        }
    }
}

/// Applies a JSON array of updates; `blob` holds the bytes of `setFile` updates.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn swift_typst_session_update(
    session: *const session::Session, request: *const u8, request_len: usize, blob: *const u8, blob_len: usize,
) -> *mut CompileResult {
    if session.is_null() || request.is_null() || request_len > isize::MAX as usize || blob_len > isize::MAX as usize { return std::ptr::null_mut(); }
    guarded(|| {
        let request = unsafe { slice::from_raw_parts(request, request_len) };
        let blob: &[u8] = if blob.is_null() { &[] } else { unsafe { slice::from_raw_parts(blob, blob_len) } };
        unsafe { (*session).update(request, blob) }
    })
}

/// Compiles the session's current state. `options` may be empty; the
/// cancellation token may be null.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn swift_typst_session_compile(
    session: *const session::Session, options: *const u8, options_len: usize, cancellation: *const Cancellation,
) -> *mut CompileResult {
    if session.is_null() || options_len > isize::MAX as usize || (options.is_null() && options_len > 0) { return std::ptr::null_mut(); }
    guarded(|| {
        let options: &[u8] = if options.is_null() { &[] } else { unsafe { slice::from_raw_parts(options, options_len) } };
        unsafe { (*session).compile(options, cancellation.as_ref()) }
    })
}

/// Answers a JSON IDE query; the reply is the result's metadata.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn swift_typst_session_query(session: *const session::Session, request: *const u8, request_len: usize) -> *mut CompileResult {
    if session.is_null() || request.is_null() || request_len > isize::MAX as usize { return std::ptr::null_mut(); }
    guarded(|| unsafe { (*session).query(slice::from_raw_parts(request, request_len)) })
}

/// Unpacks a package archive (`.tar.gz`). `request` is JSON
/// (`{"spec": "@preview/name:1.0.0", "limits": {...}}`); the result's data
/// holds the files, its metadata lists them as ranges plus the manifest and
/// the archive's SHA-256. No file system or network access.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn swift_typst_package_unpack(request: *const u8, request_len: usize, archive: *const u8, archive_len: usize) -> *mut CompileResult {
    if request.is_null() || archive.is_null() || request_len > isize::MAX as usize || archive_len > isize::MAX as usize { return std::ptr::null_mut(); }
    guarded(|| {
        // SAFETY: The caller promises valid buffers of the given lengths.
        let (request, archive) = unsafe { (slice::from_raw_parts(request, request_len), slice::from_raw_parts(archive, archive_len)) };
        package::unpack_request(request, archive)
    })
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn swift_typst_session_free(session: *mut session::Session) {
    // Dropping deeply nested sources and layouts recurses as well.
    if !session.is_null() { on_large_stack(|| drop(unsafe { Box::from_raw(session) })); }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::{Value, json};

    fn request(source: &str, extra: Value) -> (Vec<u8>, Vec<u8>) {
        let mut request = json!({
            "main": "main.typ",
            "files": [{"path": "main.typ", "package": null, "offset": 0, "length": source.len()}],
            "fonts": [], "bundledFonts": true, "inputs": {},
            "clockUnixSeconds": null, "localOffsetSeconds": 0,
            "pdf": {"standards": [], "tagged": true, "pageRanges": null, "creationTimestamp": 0},
            "cacheRetention": 10,
        });
        let (target, extra) = (request.as_object_mut().unwrap(), extra.as_object().unwrap().clone());
        for (key, value) in extra {
            if key == "pdf" {
                target["pdf"].as_object_mut().unwrap().extend(value.as_object().unwrap().clone());
            } else {
                target.insert(key, value);
            }
        }
        (serde_json::to_vec(&request).unwrap(), source.as_bytes().to_vec())
    }

    fn run(source: &str, extra: Value, set: Option<&FontSet>, token: Option<&Cancellation>) -> (Value, Vec<u8>) {
        let (request, blob) = request(source, extra);
        let output = compile(&request, &blob, set, token);
        (serde_json::from_slice(&output.metadata).unwrap(), output.pdf)
    }

    fn contains(haystack: &[u8], needle: &str) -> bool {
        haystack.windows(needle.len()).any(|w| w == needle.as_bytes())
    }

    #[test]
    fn reports_label_positions_and_metadata_values() {
        let source = "#set page(width: 200pt, height: 200pt, margin: 20pt)\n\
            #metadata((id: \"b1\", start: 0, end: 7)) <vm-src>\nFirst block\n\
            #pagebreak()\n= Heading <intro>\n#metadata((id: \"b2\", start: 8, end: 20)) <vm-src>\nSecond";
        let (meta, pdf) = run(source, json!({"labels": ["vm-src", "intro"]}), None, None);
        assert_eq!(meta["status"], "ok", "{meta}");
        assert!(pdf.starts_with(b"%PDF-"));
        let positions = meta["positions"].as_array().unwrap();
        assert_eq!(positions.len(), 3, "{positions:?}");
        assert_eq!(positions[0]["label"], "vm-src");
        assert_eq!(positions[0]["page"], 1);
        assert_eq!(positions[0]["value"], json!({"id": "b1", "start": 0, "end": 7}));
        assert_eq!(positions[1]["page"], 2);
        assert_eq!(positions[1]["value"]["id"], "b2");
        assert_eq!(positions[2]["label"], "intro");
        assert_eq!(positions[2]["page"], 2);
        assert!(positions[2]["value"].is_null());
        for p in positions {
            let (x, y) = (p["x"].as_f64().unwrap(), p["y"].as_f64().unwrap());
            assert!((19.0..=200.0).contains(&x) && (19.0..=200.0).contains(&y), "{p}");
        }
    }

    #[test]
    fn rejects_invalid_labels() {
        let (meta, _) = run("Hi", json!({"labels": ["bad label"]}), None, None);
        assert_eq!(meta["status"], "invalidRequest");
        let (meta, _) = run("Hi", json!({"labels": ["missing"]}), None, None);
        assert_eq!(meta["status"], "ok");
        assert_eq!(meta["positions"], json!([]));
    }

    #[test]
    fn honours_cancellation_before_and_after_layout() {
        let token = Cancellation(AtomicBool::new(true));
        let (meta, pdf) = run("Hi", json!({}), None, Some(&token));
        assert_eq!(meta["status"], "cancelled");
        assert!(pdf.is_empty());
        let token = Cancellation(AtomicBool::new(false));
        let (meta, _) = run("Hi", json!({}), None, Some(&token));
        assert_eq!(meta["status"], "ok");
    }

    #[test]
    fn overrides_pdf_creator_and_identifier() {
        let (_, auto) = run("Hi", json!({}), None, None);
        assert!(contains(&auto, "Typst 0.15.1"));
        let (meta, custom) = run("Hi", json!({"pdf": {"creatorMode": "custom", "creator": "View Markdown", "ident": "doc-1"}}), None, None);
        assert_eq!(meta["status"], "ok");
        assert!(contains(&custom, "View Markdown") && !contains(&custom, "Typst 0.15.1"));
        let (_, again) = run("Hi", json!({"pdf": {"creatorMode": "custom", "creator": "View Markdown", "ident": "doc-1"}}), None, None);
        assert_eq!(custom, again, "fixed timestamp and identifier give identical PDFs");
        let (_, none) = run("Hi", json!({"pdf": {"creatorMode": "none"}}), None, None);
        assert!(!contains(&none, "Typst 0.15.1"));
        for bad in [json!({"creatorMode": "custom"}), json!({"creatorMode": "other"}), json!({"ident": ""})] {
            let (meta, _) = run("Hi", json!({"pdf": bad}), None, None);
            assert_eq!(meta["status"], "invalidRequest");
        }
    }

    #[test]
    fn compiles_with_shared_font_set_without_bundled_fonts() {
        let set = FontSet::new([include_bytes!("../fonts/STIXTwoText-Regular.otf").as_slice()]).unwrap();
        let source = "#set text(font: \"STIX Two Text\")\nHello";
        for _ in 0..2 {
            let (meta, pdf) = run(source, json!({"bundledFonts": false}), Some(&set), None);
            assert_eq!(meta["status"], "ok");
            assert_eq!(meta["diagnostics"], json!([]));
            assert!(contains(&pdf, "STIXTwoText"));
        }
        let (meta, _) = run(source, json!({"bundledFonts": false}), None, None);
        assert!(!meta["diagnostics"].as_array().unwrap().is_empty(), "no font without the set");
    }

    /// Runs `f` on a thread with the stack of a Swift concurrency or GCD
    /// thread on Apple platforms. An overflow aborts the test process.
    fn on_small_stack(f: impl FnOnce() + Send + 'static) {
        std::thread::Builder::new().stack_size(512 << 10).spawn(f).unwrap().join().unwrap();
    }

    fn status(result: *mut CompileResult) -> Value {
        let result = unsafe { Box::from_raw(result) };
        serde_json::from_slice(&result.metadata).unwrap()
    }

    /// Input that overflowed a 512 KiB stack before calls got a larger one.
    fn deeply_nested() -> [(&'static str, String, &'static str); 4] {
        [
            ("svg", "#let s = \"<svg xmlns='http://www.w3.org/2000/svg' width='9' height='9'>\" \
                + \"<g>\" * 900 + \"</g>\" * 900 + \"</svg>\"\n#image(bytes(s))".into(), "ok"),
            ("content", "#let a = [x]\n#for _ in range(3000) { a = [#a y] }\n#a".into(), "ok"),
            ("value", "#let a = ()\n#let b = ()\n#for _ in range(5000) { a = (a,); b = (b,) }\n#(a == b)".into(), "ok"),
            ("operators", format!("#(1{})", "+1".repeat(3000)), "ok"),
        ]
    }

    #[test]
    fn compiles_deeply_nested_input_on_a_small_stack() {
        for (name, source, expected) in deeply_nested() {
            on_small_stack(move || {
                let (request, blob) = request(&source, json!({}));
                let meta = status(unsafe { swift_typst_compile(request.as_ptr(), request.len(), blob.as_ptr(), blob.len()) });
                assert_eq!(meta["status"], expected, "{name}: {meta}");
            });
        }
    }

    #[test]
    fn sessions_handle_deeply_nested_input_on_a_small_stack() {
        for (name, source, expected) in deeply_nested() {
            on_small_stack(move || unsafe {
                let (request, blob) = request(&source, json!({}));
                let session = swift_typst_session_create(
                    request.as_ptr(), request.len(), blob.as_ptr(), blob.len(), std::ptr::null(), std::ptr::null_mut());
                assert!(!session.is_null());
                for kind in ["semanticTokens", "outline", "tooltip"] {
                    let query = json!({ "kind": kind, "path": "main.typ", "offset": source.len() / 2 }).to_string();
                    let meta = status(swift_typst_session_query(session, query.as_ptr(), query.len()));
                    assert_eq!(meta["status"], "ok", "{name} {kind}: {meta}");
                }
                let meta = status(swift_typst_session_compile(session, std::ptr::null(), 0, std::ptr::null()));
                assert_eq!(meta["status"], expected, "{name}: {meta}");
                swift_typst_session_free(session);
            });
        }
    }

    #[test]
    fn panics_on_the_large_stack_are_reported() {
        on_small_stack(|| {
            let meta = status(guarded(|| panic!("expected by the test")));
            assert_eq!(meta["status"], "bridgeError");
        });
    }

    #[test]
    fn many_distinct_revisions_with_eviction() {
        for revision in 0..30 {
            let source = format!("= Revision {revision}\n{}", "Lorem ipsum dolor sit amet. ".repeat(revision + 1));
            let (meta, _) = run(&source, json!({"cacheRetention": 2}), None, None);
            assert_eq!(meta["status"], "ok");
        }
        let (meta, _) = run("Hi", json!({"cacheRetention": 0}), None, None);
        assert_eq!(meta["status"], "ok");
    }
}
