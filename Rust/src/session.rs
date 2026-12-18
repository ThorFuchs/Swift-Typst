//! A long-lived editing session: one world, incrementally updated sources and
//! the last laid-out document. Compiles and IDE queries share both, so the
//! preview and the language services never run a second engine.
//!
//! All offsets crossing this boundary are UTF-8 byte offsets into the named
//! source. Paths are project-relative virtual paths; package files are shown
//! as `@namespace/name:version/path`.

use std::{num::NonZeroUsize, sync::{Arc, Mutex}};
use serde::{Deserialize, Serialize};
use serde_json::{Value as Json, json};
use typst::{
    WorldExt,
    foundations::{Repr, Value},
    introspection::PagedPosition,
    layout::{Abs, Point},
    syntax::{LinkedNode, Side, Source, SyntaxKind, SyntaxNode, Tag, highlight},
};
use typst_ide::{Completion, CompletionKind, Definition, Jump, Tooltip};
use typst_layout::PagedDocument;
use crate::{
    CompileResult, Cancellation, PDFOptions, Request, compile_world, configuration_error, labels, pdf_options,
    fonts::FontSet, world::{MemoryWorld, PackageFile, display_id},
};

pub struct Session {
    state: Mutex<State>,
}

struct State {
    world: MemoryWorld,
    /// Increments on every update; a compile only publishes its document
    /// when no update happened while it ran.
    revision: u64,
    document: Option<Arc<PagedDocument>>,
    /// The revision `document` was laid out from.
    document_revision: u64,
}

/// Options for `Session::compile`. Everything is optional.
#[derive(Deserialize, Default)]
#[serde(rename_all = "camelCase", default)]
struct CompileOptions {
    pdf: PDFOptions,
    /// When false, only layout runs; the PDF stays empty. Defaults to true.
    export: Option<bool>,
    cache_retention: Option<usize>,
    labels: Vec<String>,
    /// Overrides the session clock for this compile only.
    clock: Option<Clock>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct Clock { unix_seconds: Option<i64>, local_offset_seconds: i32 }

#[derive(Deserialize)]
#[serde(tag = "kind", rename_all = "camelCase")]
enum Update {
    #[serde(rename_all = "camelCase")]
    SetSource { path: String, text: String },
    #[serde(rename_all = "camelCase")]
    SetFile { path: String, offset: usize, length: usize },
    #[serde(rename_all = "camelCase")]
    RemoveFile { path: String },
    #[serde(rename_all = "camelCase")]
    SetClock { unix_seconds: Option<i64>, local_offset_seconds: i32 },
    /// Replaces all files of a package; `files` index the update blob.
    #[serde(rename_all = "camelCase")]
    SetPackage { spec: String, files: Vec<PackageFileRange> },
    #[serde(rename_all = "camelCase")]
    RemovePackage { spec: String },
    /// Sets the packages offered by `@namespace/` completions.
    #[serde(rename_all = "camelCase")]
    SetPackageIndex { entries: Vec<PackageIndexEntry> },
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct PackageFileRange { path: String, offset: usize, length: usize }

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct PackageIndexEntry { spec: String, #[serde(default)] description: Option<String> }

#[derive(Deserialize)]
#[serde(tag = "kind", rename_all = "camelCase")]
enum Query {
    #[serde(rename_all = "camelCase")]
    Complete { path: String, offset: usize, #[serde(default)] explicit: bool },
    #[serde(rename_all = "camelCase")]
    Tooltip { path: String, offset: usize, #[serde(default)] side: SideName },
    #[serde(rename_all = "camelCase")]
    Definition { path: String, offset: usize, #[serde(default)] side: SideName },
    #[serde(rename_all = "camelCase")]
    JumpFromClick { page: usize, x: f64, y: f64 },
    #[serde(rename_all = "camelCase")]
    JumpFromCursor { path: String, offset: usize },
    #[serde(rename_all = "camelCase")]
    SemanticTokens { path: String },
    #[serde(rename_all = "camelCase")]
    Outline { path: String },
    /// One-click fixes for a diagnostic of the last compile.
    Fixes(crate::fixes::FixRequest),
    /// The labels of the last laid-out document, then the bibliography keys.
    Labels,
    /// SVG of the last laid-out document: one page (1-based), all pages
    /// merged into one image with `gap` points between them, or every page
    /// separately.
    #[serde(rename_all = "camelCase")]
    Svg {
        #[serde(default)] page: Option<usize>,
        #[serde(default)] merged: bool,
        #[serde(default)] gap: f64,
        #[serde(default)] render_bleed: bool,
    },
    /// The main file as HTML (Typst's experimental HTML export).
    #[serde(rename_all = "camelCase")]
    Html { #[serde(default)] pretty: bool },
}

#[derive(Deserialize, Default, Clone, Copy)]
#[serde(rename_all = "camelCase")]
enum SideName { #[default] Before, After }

impl From<SideName> for Side {
    fn from(value: SideName) -> Self { match value { SideName::Before => Side::Before, SideName::After => Side::After } }
}

#[derive(Serialize, Debug, PartialEq)]
pub struct Token { pub start: usize, pub end: usize, pub tag: &'static str }

fn reply(value: Json) -> CompileResult {
    CompileResult { pdf: vec![], metadata: serde_json::to_vec(&value).unwrap_or_else(|_| b"{\"status\":\"bridgeError\"}".to_vec()) }
}

fn failure(message: impl Into<String>) -> CompileResult {
    reply(json!({ "status": "error", "message": message.into() }))
}

fn cursor(source: &Source, offset: usize) -> Result<usize, String> {
    if offset > source.text().len() || !source.text().is_char_boundary(offset) {
        return Err(format!("offset {offset} is not a character boundary"));
    }
    Ok(offset)
}

fn point(position: &PagedPosition) -> Json {
    json!({ "page": position.page.get(), "x": position.point.x.to_pt(), "y": position.point.y.to_pt() })
}

impl Session {
    pub fn new(request: &[u8], blob: &[u8], font_set: Option<&FontSet>) -> Result<Self, String> {
        let request: Request = serde_json::from_slice(request).map_err(|e| e.to_string())?;
        let world = MemoryWorld::new(&request, blob, font_set)?;
        Ok(Self { state: Mutex::new(State { world, revision: 0, document: None, document_revision: 0 }) })
    }

    fn lock(&self) -> std::sync::MutexGuard<'_, State> {
        // A panic while holding the lock leaves plain data behind; keep going.
        self.state.lock().unwrap_or_else(|poisoned| poisoned.into_inner())
    }

    fn snapshot(&self) -> (MemoryWorld, Option<Arc<PagedDocument>>) {
        let state = self.lock();
        (state.world.clone(), state.document.clone())
    }

    /// Applies a batch of updates atomically: either all apply or none.
    pub fn update(&self, request: &[u8], blob: &[u8]) -> CompileResult {
        let updates: Vec<Update> = match serde_json::from_slice(request) {
            Ok(value) => value, Err(error) => return failure(error.to_string()),
        };
        let mut state = self.lock();
        let mut world = state.world.clone();
        let mut edits = Vec::new();
        for update in updates {
            let outcome = match update {
                Update::SetSource { path, text } => world.set_source(&path, &text)
                    .map(|range| edits.push(json!({ "path": path, "start": range.start, "end": range.end }))),
                Update::SetFile { path, offset, length } => match offset.checked_add(length).and_then(|end| blob.get(offset..end)) {
                    Some(data) => world.set_file(&path, data),
                    None => Err(format!("file range out of bounds: {path}")),
                },
                Update::RemoveFile { path } => world.remove_file(&path),
                Update::SetClock { unix_seconds, local_offset_seconds } => world.set_clock(unix_seconds, local_offset_seconds),
                Update::SetPackage { spec, files } => files.iter()
                    .map(|file| match file.offset.checked_add(file.length).and_then(|end| blob.get(file.offset..end)) {
                        Some(data) => Ok(PackageFile { path: &file.path, data }),
                        None => Err(format!("file range out of bounds: {spec}/{}", file.path)),
                    })
                    .collect::<Result<Vec<_>, _>>()
                    .and_then(|files| world.set_package(&spec, &files)),
                Update::RemovePackage { spec } => world.remove_package(&spec),
                Update::SetPackageIndex { entries } => world.set_package_index(
                    &entries.into_iter().map(|e| (e.spec, e.description)).collect::<Vec<_>>()),
            };
            if let Err(message) = outcome { return failure(message); }
        }
        state.world = world;
        state.revision += 1;
        reply(json!({ "status": "ok", "revision": state.revision, "edits": edits }))
    }

    pub fn compile(&self, options: &[u8], token: Option<&Cancellation>) -> CompileResult {
        let options: CompileOptions = if options.is_empty() { CompileOptions::default() } else {
            match serde_json::from_slice(options) { Ok(value) => value, Err(error) => return configuration_error(error.to_string()) }
        };
        let pdf = match pdf_options(&options.pdf) { Ok(value) => value, Err(message) => return configuration_error(message) };
        let labels = match labels(&options.labels) { Ok(value) => value, Err(message) => return configuration_error(message) };
        let (mut world, revision) = { let state = self.lock(); (state.world.clone(), state.revision) };
        if let Some(clock) = options.clock && let Err(message) = world.set_clock(clock.unix_seconds, clock.local_offset_seconds) {
            return configuration_error(message);
        }
        let (output, document) = compile_world(&world, &pdf, &labels, options.export.unwrap_or(true), token);
        if let Some(document) = document {
            let mut state = self.lock();
            // Keep the newest layout; a stale compile must not replace it.
            if state.document.is_none() || revision >= state.document_revision {
                state.document = Some(Arc::new(document));
                state.document_revision = revision;
            }
        }
        if let Some(retention) = options.cache_retention { typst::comemo::evict(retention); }
        output
    }

    pub fn query(&self, request: &[u8]) -> CompileResult {
        let query: Query = match serde_json::from_slice(request) {
            Ok(value) => value, Err(error) => return failure(error.to_string()),
        };
        let (world, document) = self.snapshot();
        match answer(&world, document.as_deref(), query) {
            Ok(result) => reply(json!({ "status": "ok", "result": result })),
            Err(message) => failure(message),
        }
    }
}

fn answer(world: &MemoryWorld, document: Option<&PagedDocument>, query: Query) -> Result<Json, String> {
    Ok(match query {
        Query::Complete { path, offset, explicit } => {
            let source = world.project_source(&path)?;
            let cursor = cursor(&source, offset)?;
            match typst_ide::autocomplete(world, document, &source, cursor, explicit) {
                None => Json::Null,
                Some((from, items)) => json!({ "from": from, "completions": items.iter().map(completion).collect::<Vec<_>>() }),
            }
        }
        Query::Tooltip { path, offset, side } => {
            let source = world.project_source(&path)?;
            match typst_ide::tooltip(world, document, &source, cursor(&source, offset)?, side.into()) {
                None => Json::Null,
                Some(Tooltip::Text(value)) => json!({ "kind": "text", "value": value }),
                Some(Tooltip::Code(value)) => json!({ "kind": "code", "value": value }),
            }
        }
        Query::Definition { path, offset, side } => {
            let source = world.project_source(&path)?;
            match typst_ide::definition(world, document, &source, cursor(&source, offset)?, side.into()) {
                None => Json::Null,
                Some(Definition::Span(span)) => match (span.id(), world.range(span)) {
                    (Some(id), Some(range)) => json!({ "kind": "span", "path": display_id(id), "start": range.start, "end": range.end }),
                    _ => Json::Null,
                },
                Some(Definition::File(id)) => json!({ "kind": "file", "path": display_id(id) }),
                Some(Definition::Std(value)) => json!({ "kind": "std", "name": std_name(&value) }),
            }
        }
        Query::JumpFromClick { page, x, y } => {
            let Some(document) = document else { return Ok(Json::Null) };
            let Some(page) = NonZeroUsize::new(page) else { return Err("pages start at 1".into()) };
            if !x.is_finite() || !y.is_finite() { return Err("coordinates must be finite".into()); }
            let position = PagedPosition { page, point: Point::new(Abs::pt(x), Abs::pt(y)) };
            match typst_ide::jump_from_click(world, document, &position) {
                None => Json::Null,
                Some(Jump::File(id, offset)) => json!({ "kind": "file", "path": display_id(id), "offset": offset }),
                Some(Jump::Url(url)) => json!({ "kind": "url", "url": url.as_str() }),
                Some(Jump::Position(position)) => {
                    let mut value = point(&position);
                    value["kind"] = json!("position");
                    value
                }
            }
        }
        Query::JumpFromCursor { path, offset } => {
            let source = world.project_source(&path)?;
            let cursor = cursor(&source, offset)?;
            match document {
                None => json!([]),
                Some(document) => Json::Array(typst_ide::jump_from_cursor(document, &source, cursor).iter().map(point).collect()),
            }
        }
        Query::SemanticTokens { path } => json!(semantic_tokens(&world.project_source(&path)?)),
        Query::Outline { path } => json!(outline(&world.project_source(&path)?)),
        Query::Html { pretty } => html(world, pretty),
        Query::Fixes(request) => json!(crate::fixes::fixes(world, document, &request)?),
        Query::Labels => match document {
            None => json!([]),
            Some(document) => json!(document_labels(document)),
        },
        Query::Svg { page, merged, gap, render_bleed } => {
            let Some(document) = document else { return Ok(Json::Null) };
            let options = typst_svg::SvgOptions { render_bleed, pretty: false };
            if let Some(page) = page {
                let Some(index) = page.checked_sub(1) else { return Err("pages start at 1".into()) };
                let Some(page) = document.pages().get(index) else {
                    return Err(format!("page {page} is out of range; the document has {} pages", document.pages().len()));
                };
                json!(typst_svg::svg(page, &options))
            } else if merged {
                if !gap.is_finite() || gap < 0.0 { return Err("gap must be a finite, non-negative length".into()); }
                json!(typst_svg::svg_merged(document, &options, Abs::pt(gap)))
            } else {
                json!(document.pages().iter().map(|page| typst_svg::svg(page, &options)).collect::<Vec<_>>())
            }
        }
    })
}

/// Compiles the main file for the HTML target and encodes it. Typst's notice
/// that HTML export is experimental is left out: callers say so themselves.
fn html(world: &MemoryWorld, pretty: bool) -> Json {
    let world = world.for_html().with_fresh_probe();
    let compiled = typst::compile::<typst_html::HtmlDocument>(&world);
    let mut diagnostics: Vec<_> = compiled.warnings.iter()
        .filter(|item| !(item.span.is_detached() && item.message.starts_with("html export is under active development")))
        .map(|item| crate::diagnostic(&world, item))
        .collect();
    let html = match compiled.output {
        Ok(document) => match typst_html::html(&document, &typst_html::HtmlOptions { pretty }) {
            Ok(text) => Some(text),
            Err(errors) => { diagnostics.extend(errors.iter().map(|item| crate::diagnostic(&world, item))); None }
        },
        Err(errors) => { diagnostics.extend(errors.iter().map(|item| crate::diagnostic(&world, item))); None }
    };
    json!({ "html": html, "diagnostics": diagnostics, "missingPackages": world.missing_packages() })
}

/// A label of a laid-out document, or a bibliography key.
#[derive(Serialize, Debug, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct LabelInfo {
    /// The label without angle brackets.
    pub name: String,
    /// What the label is attached to as plain text, such as a figure's
    /// caption or a heading's body.
    pub detail: Option<String>,
    /// Whether this is a key of a bibliography rather than a label.
    pub bibliography: bool,
}

/// The labels of a document in order, without duplicates, then the keys of
/// its bibliographies, as typst-ide offers them for `@` references.
pub fn document_labels(document: &PagedDocument) -> Vec<LabelInfo> {
    let (items, split) = typst_ide::analyze_labels(document);
    items.into_iter().enumerate().map(|(index, (label, detail))| LabelInfo {
        name: label.resolve().to_string(),
        detail: detail.map(|text| text.to_string()).filter(|text| !text.is_empty()),
        bibliography: index >= split,
    }).collect()
}

/// A markup heading (`= Title`) of a source, for outlines.
#[derive(Serialize, Debug, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct Heading {
    /// 1 for `=`, 2 for `==` and so on.
    pub level: usize,
    /// The heading's text without markup, whitespace collapsed.
    pub title: String,
    /// The heading, from its marker to the end of its text or its label.
    pub start: usize,
    pub end: usize,
    /// The heading's text, without marker and label.
    pub title_start: usize,
    pub title_end: usize,
    /// The label right after the heading (`= Intro <intro>`), without brackets.
    pub label: Option<String>,
}

/// The markup headings of a source in order, from the parser alone, so
/// outlines work before and without a compile. Headings created by code
/// (`#heading[...]`, show rules) are not included.
pub fn outline(source: &Source) -> Vec<Heading> {
    fn walk(node: &LinkedNode, text: &str, headings: &mut Vec<Heading>) {
        if node.kind() == SyntaxKind::Heading {
            let range = node.range();
            let level = node.children()
                .find(|child| child.kind() == SyntaxKind::HeadingMarker)
                .map_or(1, |marker| marker.leaf_text().len());
            let body = node.children().find(|child| child.kind() == SyntaxKind::Markup);
            let mut title = String::new();
            if let Some(body) = &body { plain_text(body.get(), &mut title); }
            let (title_start, title_end) = body.map_or((range.end, range.end), |body| trimmed(text, body.range()));
            let label = following_label(node);
            headings.push(Heading {
                level,
                title: title.split_whitespace().collect::<Vec<_>>().join(" "),
                start: range.start,
                end: label.as_ref().map_or(range.end, |(_, end)| *end),
                title_start,
                title_end,
                label: label.map(|(name, _)| name),
            });
        }
        for child in node.children() { walk(&child, text, headings); }
    }
    let mut headings = Vec::new();
    walk(&LinkedNode::new(source.root()), source.text(), &mut headings);
    headings
}

/// The range without leading and trailing whitespace.
fn trimmed(text: &str, range: std::ops::Range<usize>) -> (usize, usize) {
    let slice = &text[range.clone()];
    let start = range.start + (slice.len() - slice.trim_start().len());
    let end = range.end - (slice.len() - slice.trim_end().len());
    (start, end.max(start))
}

/// A label after a heading on the same line, with the label's end offset.
fn following_label(heading: &LinkedNode) -> Option<(String, usize)> {
    let mut sibling = heading.next_sibling_with_trivia();
    while let Some(node) = sibling {
        match node.kind() {
            SyntaxKind::Space if !node.leaf_text().contains('\n') => sibling = node.next_sibling_with_trivia(),
            SyntaxKind::Label => {
                let text = node.leaf_text().as_str();
                let name = text.strip_prefix('<').and_then(|t| t.strip_suffix('>')).unwrap_or(text);
                return Some((name.to_string(), node.range().end));
            }
            _ => return None,
        }
    }
    None
}

/// The visible text of markup: text, spaces, escapes, shorthands, quotes and
/// raw text; markers, code and labels are left out, but content blocks of
/// code (`#emph[...]`) are read.
fn plain_text(node: &SyntaxNode, out: &mut String) {
    match node.kind() {
        SyntaxKind::Text | SyntaxKind::Shorthand | SyntaxKind::SmartQuote | SyntaxKind::Link => out.push_str(node.leaf_text()),
        SyntaxKind::Space | SyntaxKind::Linebreak => out.push(' '),
        SyntaxKind::Escape => {
            let text = node.leaf_text().as_str();
            out.push_str(text.strip_prefix('\\').unwrap_or(text));
        }
        SyntaxKind::Equation => out.push_str(&node.full_text()),
        SyntaxKind::Label | SyntaxKind::Str | SyntaxKind::RawLang | SyntaxKind::RawDelim => {}
        SyntaxKind::Ref => out.push_str(&node.full_text()),
        _ => for child in node.children() { plain_text(child, out); },
    }
}

fn completion(item: &Completion) -> Json {
    let (kind, symbol) = match &item.kind {
        CompletionKind::Syntax => ("syntax", None),
        CompletionKind::Func => ("function", None),
        CompletionKind::Type => ("type", None),
        CompletionKind::Param => ("parameter", None),
        CompletionKind::Constant => ("constant", None),
        CompletionKind::Path => ("path", None),
        CompletionKind::Package => ("package", None),
        CompletionKind::Label => ("label", None),
        CompletionKind::Font => ("font", None),
        CompletionKind::Symbol(symbol) => ("symbol", Some(symbol.as_str())),
    };
    json!({ "kind": kind, "symbol": symbol, "label": item.label, "apply": item.apply, "detail": item.detail })
}

fn std_name(value: &Value) -> String {
    match value {
        Value::Func(func) => func.name().unwrap_or("function").to_string(),
        Value::Type(ty) => ty.short_name().to_string(),
        Value::Module(module) => module.name().map(|name| name.to_string()).unwrap_or_default(),
        other => other.repr().to_string(),
    }
}

fn tag_name(tag: Tag) -> &'static str {
    tag.css_class().strip_prefix("typ-").unwrap_or(tag.css_class())
}

/// Highlighting tokens for a whole source, from the Typst parser itself.
/// Leaves inherit the innermost tagged ancestor (e.g. text inside a heading),
/// and adjacent tokens with the same tag are merged. Whitespace is skipped.
pub fn semantic_tokens(source: &Source) -> Vec<Token> {
    fn walk(node: &LinkedNode, inherited: Option<Tag>, tokens: &mut Vec<Token>) {
        let tag = highlight(node).or(inherited);
        if node.children().len() == 0 {
            let range = node.range();
            let Some(tag) = tag else { return };
            if range.is_empty() || node.kind() == SyntaxKind::Space { return; }
            let name = tag_name(tag);
            if let Some(last) = tokens.last_mut().filter(|last| last.end == range.start && last.tag == name) {
                last.end = range.end;
            } else {
                tokens.push(Token { start: range.start, end: range.end, tag: name });
            }
            return;
        }
        for child in node.children() { walk(&child, tag, tokens); }
    }
    let mut tokens = Vec::new();
    walk(&LinkedNode::new(source.root()), None, &mut tokens);
    tokens
}

#[cfg(test)]
mod tests {
    use super::*;

    fn session(text: &str) -> Session {
        let request = json!({
            "main": "main.typ",
            "files": [{ "path": "main.typ", "offset": 0, "length": text.len() }],
            "fonts": [], "bundledFonts": true, "inputs": {},
            "clockUnixSeconds": null, "localOffsetSeconds": 0,
            "pdf": { "standards": [], "tagged": false, "pageRanges": null, "creationTimestamp": null },
        });
        Session::new(&serde_json::to_vec(&request).unwrap(), text.as_bytes(), None).unwrap()
    }

    fn metadata(result: &CompileResult) -> Json { serde_json::from_slice(&result.metadata).unwrap() }

    fn query(session: &Session, value: Json) -> Json {
        let output = metadata(&session.query(&serde_json::to_vec(&value).unwrap()));
        assert_eq!(output["status"], "ok", "{output}");
        output["result"].clone()
    }

    fn set(session: &Session, text: &str) -> Json {
        let updates = json!([{ "kind": "setSource", "path": "main.typ", "text": text }]);
        metadata(&session.update(&serde_json::to_vec(&updates).unwrap(), &[]))
    }

    #[test]
    fn completes_local_bindings_after_an_update() {
        let session = session("Hello");
        let text = "#let greeting = [Hi]\n#gree";
        let update = set(&session, text);
        assert_eq!(update["status"], "ok");
        assert_eq!(update["revision"], 1);
        let result = query(&session, json!({ "kind": "complete", "path": "main.typ", "offset": text.len(), "explicit": false }));
        assert_eq!(result["from"], text.len() - 4);
        let labels: Vec<_> = result["completions"].as_array().unwrap().iter().map(|c| c["label"].as_str().unwrap().to_owned()).collect();
        assert!(labels.contains(&"greeting".to_owned()), "{labels:?}");
    }

    #[test]
    fn hovers_and_finds_definitions() {
        let text = "#let answer = 40 + 2\n#answer";
        let session = session(text);
        let offset = text.rfind("answer").unwrap() + 2;
        let tooltip = query(&session, json!({ "kind": "tooltip", "path": "main.typ", "offset": offset }));
        assert_eq!(tooltip["kind"], "code");
        assert_eq!(tooltip["value"], "42");
        let definition = query(&session, json!({ "kind": "definition", "path": "main.typ", "offset": offset }));
        assert_eq!(definition["kind"], "span");
        assert_eq!(definition["path"], "main.typ");
        assert_eq!(&text[definition["start"].as_u64().unwrap() as usize..definition["end"].as_u64().unwrap() as usize], "answer");
        let std = query(&session, json!({ "kind": "definition", "path": "main.typ", "offset": 2 }));
        assert!(std.is_null() || std["kind"] == "span", "{std}");
        let session = self::session("#strong[x]");
        let std = query(&session, json!({ "kind": "definition", "path": "main.typ", "offset": 3 }));
        assert_eq!(std, json!({ "kind": "std", "name": "strong" }));
    }

    #[test]
    fn jumps_between_source_and_layout() {
        let text = "= Title\n\nSome body text.";
        let session = session(text);
        assert_eq!(query(&session, json!({ "kind": "jumpFromCursor", "path": "main.typ", "offset": 12 })), json!([]));
        let output = metadata(&session.compile(br#"{"export":false}"#, None));
        assert_eq!(output["status"], "ok");
        assert_eq!(output["documentPageCount"], 1);
        let positions = query(&session, json!({ "kind": "jumpFromCursor", "path": "main.typ", "offset": 12 }));
        let position = &positions[0];
        assert_eq!(position["page"], 1);
        let click = query(&session, json!({ "kind": "jumpFromClick", "page": 1,
            "x": position["x"].as_f64().unwrap() + 1.0, "y": position["y"].as_f64().unwrap() - 2.0 }));
        assert_eq!(click["kind"], "file");
        assert_eq!(click["path"], "main.typ");
        let offset = click["offset"].as_u64().unwrap() as usize;
        assert!((9..text.len()).contains(&offset), "{click}");
    }

    #[test]
    fn exports_and_reports_errors_through_the_session() {
        let session = session("Hello");
        let output = session.compile(b"", None);
        assert_eq!(metadata(&output)["status"], "ok");
        assert!(output.pdf.starts_with(b"%PDF"));
        set(&session, "#undefined");
        let output = metadata(&session.compile(b"{}", None));
        assert_eq!(output["status"], "compilationFailed");
        // The last good layout stays available for queries.
        assert!(session.lock().document.is_some());
    }

    #[test]
    fn rejects_bad_updates_atomically() {
        let session = session("Hello");
        let updates = json!([
            { "kind": "setSource", "path": "chapter.typ", "text": "x" },
            { "kind": "removeFile", "path": "main.typ" },
        ]);
        let output = metadata(&session.update(&serde_json::to_vec(&updates).unwrap(), &[]));
        assert_eq!(output["status"], "error");
        assert!(session.lock().world.project_source("chapter.typ").is_err());
        assert_eq!(session.lock().revision, 0);
        let output = metadata(&session.query(br#"{"kind":"complete","path":"main.typ","offset":99}"#));
        assert_eq!(output["status"], "error");
    }

    #[test]
    fn tokens_come_from_the_parser() {
        let text = "= Intro <intro>\n#let x = 1 // note\n*bold* $a + b$";
        let source = Source::detached(text);
        let tokens: Vec<_> = semantic_tokens(&source).into_iter().map(|t| (&text[t.start..t.end], t.tag)).collect();
        for expected in [("=", "heading"), ("Intro", "heading"), ("<intro>", "label"), ("#let", "key"), ("1", "num"), ("// note", "comment"), ("*bold*", "strong")] {
            assert!(tokens.iter().any(|t| *t == expected), "missing {expected:?} in {tokens:?}");
        }
    }

    #[test]
    fn outline_lists_markup_headings() {
        let text = "= Intro <intro>\nText\n== *Bold* and _emph_ \\# x\n#[=== Nested]\n```\n= not a heading\n```\n#heading[Code]\n= $a^2$ #emph[Done]\n";
        let headings = outline(&Source::detached(text));
        let summary: Vec<_> = headings.iter().map(|h| (h.level, h.title.as_str(), h.label.as_deref())).collect();
        assert_eq!(summary, [
            (1, "Intro", Some("intro")),
            (2, "Bold and emph # x", None),
            (3, "Nested", None),
            (1, "$a^2$ Done", None),
        ]);
        let first = &headings[0];
        assert_eq!(&text[first.start..first.end], "= Intro <intro>");
        assert_eq!(&text[first.title_start..first.title_end], "Intro");
        let second = &headings[1];
        assert_eq!(&text[second.start..second.end], "== *Bold* and _emph_ \\# x");
    }

    #[test]
    fn exports_html_with_mathml_and_diagnostics() {
        let session = session("#set document(title: [Bericht])\n= Einleitung\nText mit *fett* und $x^2$.\n#html.elem(\"aside\")[Hinweis]");
        let result = query(&session, json!({ "kind": "html" }));
        let html = result["html"].as_str().unwrap();
        assert!(html.starts_with("<!DOCTYPE html>"), "{html}");
        assert!(html.contains("<title>Bericht</title>"), "{html}");
        assert!(html.contains("<h2>Einleitung</h2>"), "{html}");
        assert!(html.contains("<strong>fett</strong>"), "{html}");
        assert!(html.contains("<math"), "MathML for equations: {html}");
        assert!(html.contains("<aside>Hinweis</aside>"), "the html module is available: {html}");
        assert_eq!(result["diagnostics"], json!([]), "the experimental notice is left out");
        assert_eq!(result["missingPackages"], json!([]));

        let pretty = query(&session, json!({ "kind": "html", "pretty": true }));
        assert!(pretty["html"].as_str().unwrap().contains("\n  <head>"), "{pretty}");

        set(&session, "= Fine\n#undefined");
        let failed = query(&session, json!({ "kind": "html" }));
        assert_eq!(failed["html"], Json::Null);
        assert_eq!(failed["diagnostics"][0]["severity"], "error", "{failed}");
        assert!(failed["diagnostics"][0]["message"].as_str().unwrap().contains("unknown variable"), "{failed}");
    }

    #[test]
    fn paged_compiles_keep_the_html_module_out() {
        let session = session("#html.elem(\"p\")[x]");
        let output = metadata(&session.compile(&[], None));
        assert_eq!(output["status"], "compilationFailed", "{output}");
        let html = query(&session, json!({ "kind": "html" }));
        assert!(html["html"].as_str().unwrap().contains("<p>x</p>"), "{html}");
    }

    #[test]
    fn outline_through_a_session_query() {
        let session = session("= One\n== Two");
        let result = query(&session, json!({ "kind": "outline", "path": "main.typ" }));
        assert_eq!(result[1]["level"], 2);
        assert_eq!(result[1]["title"], "Two");
        assert_eq!(result[1]["titleStart"], 9);
        assert_eq!(result[1]["titleEnd"], 12);
        assert_eq!(result[0]["label"], Json::Null);
    }

    fn compile(session: &Session) -> Json {
        metadata(&session.compile(br#"{"export": false}"#, None))
    }

    fn update(session: &Session, updates: Json, blob: &[u8]) -> Json {
        metadata(&session.update(&serde_json::to_vec(&updates).unwrap(), blob))
    }

    fn set_package(session: &Session, spec: &str, files: &[(&str, &str)]) -> Json {
        let mut blob = Vec::new();
        let ranges: Vec<Json> = files.iter().map(|(path, text)| {
            let range = json!({ "path": path, "offset": blob.len(), "length": text.len() });
            blob.extend_from_slice(text.as_bytes());
            range
        }).collect();
        update(session, json!([{ "kind": "setPackage", "spec": spec, "files": ranges }]), &blob)
    }

    #[test]
    fn reports_missing_packages_until_they_are_supplied() {
        let text = "#import \"@preview/outer:1.0.0\": greet\n#greet";
        let session = session(text);
        for _ in 0..2 {
            // The second compile is served from comemo's cache and must
            // still report the package.
            let result = compile(&session);
            assert_eq!(result["status"], "compilationFailed");
            assert_eq!(result["missingPackages"], json!(["@preview/outer:1.0.0"]));
            let message = result["diagnostics"][0]["message"].as_str().unwrap();
            assert!(message.contains("package not found"), "{message}");
        }
        // The supplied package imports another one, which is reported next.
        let outer = "#import \"@preview/inner:0.2.0\": name\n#let greet = [Hello #name]";
        assert_eq!(set_package(&session, "@preview/outer:1.0.0", &[("typst.toml", "[package]"), ("lib.typ", outer)])["status"], "ok");
        // Without a manifest Typst can't find the entrypoint; supply one.
        let manifest = "[package]\nname = \"outer\"\nversion = \"1.0.0\"\nentrypoint = \"lib.typ\"";
        set_package(&session, "@preview/outer:1.0.0", &[("typst.toml", manifest), ("lib.typ", outer)]);
        let result = compile(&session);
        assert_eq!(result["missingPackages"], json!(["@preview/inner:0.2.0"]), "{result}");
        let manifest = "[package]\nname = \"inner\"\nversion = \"0.2.0\"\nentrypoint = \"lib.typ\"";
        set_package(&session, "@preview/inner:0.2.0", &[("typst.toml", manifest), ("lib.typ", "#let name = [World]")]);
        let result = compile(&session);
        assert_eq!(result["status"], "ok", "{result}");
        assert!(result.get("missingPackages").is_none(), "{result}");
        // Removing it brings the report back.
        assert_eq!(update(&session, json!([{ "kind": "removePackage", "spec": "@preview/inner:0.2.0" }]), &[])["status"], "ok");
        assert_eq!(compile(&session)["missingPackages"], json!(["@preview/inner:0.2.0"]));
    }

    #[test]
    fn missing_file_inside_a_supplied_package_is_not_a_missing_package() {
        let session = session("#import \"@preview/demo:1.0.0\"");
        let manifest = "[package]\nname = \"demo\"\nversion = \"1.0.0\"\nentrypoint = \"lib.typ\"";
        set_package(&session, "@preview/demo:1.0.0", &[("typst.toml", manifest)]);
        let result = compile(&session);
        assert_eq!(result["status"], "compilationFailed");
        assert!(result.get("missingPackages").is_none(), "{result}");
    }

    #[test]
    fn rejects_invalid_package_updates_atomically() {
        let session = session("Hi");
        for updates in [
            json!([{ "kind": "setPackage", "spec": "not a spec", "files": [{ "path": "a.typ", "offset": 0, "length": 0 }] }]),
            json!([{ "kind": "setPackage", "spec": "@preview/a:1.0.0", "files": [] }]),
            json!([{ "kind": "setPackage", "spec": "@preview/a:1.0.0", "files": [{ "path": "../a.typ", "offset": 0, "length": 0 }] }]),
            json!([{ "kind": "setPackage", "spec": "@preview/a:1.0.0", "files": [{ "path": "a.typ", "offset": 0, "length": 9 }] }]),
            json!([{ "kind": "removePackage", "spec": "@preview/a:1.0.0" }]),
            json!([{ "kind": "setPackageIndex", "entries": [{ "spec": "bad" }] }]),
        ] {
            let result = update(&session, updates.clone(), &[]);
            assert_eq!(result["status"], "error", "{updates}");
        }
        assert_eq!(set(&session, "Ho")["revision"], 1, "failed updates leave the revision alone");
    }

    #[test]
    fn completes_packages_from_the_index() {
        let text = "#import \"@\"";
        let session = session(text);
        let index = json!([{ "kind": "setPackageIndex", "entries": [
            { "spec": "@preview/cetz:0.4.2", "description": "Drawing" },
            { "spec": "@preview/cetz:0.3.0" },
        ] }]);
        assert_eq!(update(&session, index, &[])["status"], "ok");
        let result = query(&session, json!({ "kind": "complete", "path": "main.typ", "offset": text.len() - 1, "explicit": true }));
        let labels: Vec<_> = result["completions"].as_array().unwrap().iter().map(|c| c["label"].as_str().unwrap().to_owned()).collect();
        assert!(labels.iter().any(|l| l.contains("cetz:0.4.2")), "{labels:?}");
        assert!(!labels.iter().any(|l| l.contains("cetz:0.3.0")), "only the newest version without a colon: {labels:?}");
    }

    #[test]
    fn unpacked_archive_feeds_a_session() {
        let archive = crate::package::tests::package("demo", "1.0.0", "#let greet = [Hi from demo]");
        let output = crate::package::unpack_request(br#"{"spec":"@preview/demo:1.0.0"}"#, &archive);
        let meta = metadata(&output);
        let session = session("#import \"@preview/demo:1.0.0\": greet\n#greet");
        let updates = json!([{ "kind": "setPackage", "spec": "@preview/demo:1.0.0", "files": meta["files"] }]);
        assert_eq!(update(&session, updates, &output.pdf)["status"], "ok");
        assert_eq!(compile(&session)["status"], "ok");
    }

    /// Compiles `text`, then asks for the fixes of the first diagnostic whose
    /// message starts with `message`.
    fn fixes_for(session: &Session, text: &str, message: &str) -> Vec<Json> {
        set(session, text);
        let output = compile(session);
        let diagnostics = output["diagnostics"].as_array().unwrap();
        let diagnostic = diagnostics.iter().find(|d| d["message"].as_str().unwrap().starts_with(message))
            .unwrap_or_else(|| panic!("no `{message}` in {output}"));
        let hints: Vec<Json> = diagnostic["hints"].as_array().unwrap().iter().map(|h| h["message"].clone()).collect();
        query(session, json!({
            "kind": "fixes", "path": "main.typ", "start": diagnostic["start"], "end": diagnostic["end"],
            "message": diagnostic["message"], "hints": hints,
        })).as_array().unwrap().clone()
    }

    fn applied(text: &str, fix: &Json) -> String {
        let mut text = text.to_owned();
        let mut edits = fix["edits"].as_array().unwrap().clone();
        edits.sort_by_key(|e| std::cmp::Reverse(e["start"].as_u64().unwrap()));
        for edit in edits {
            let range = edit["start"].as_u64().unwrap() as usize..edit["end"].as_u64().unwrap() as usize;
            text.replace_range(range, edit["text"].as_str().unwrap());
        }
        text
    }

    fn preferred(fixes: &[Json]) -> &Json {
        let preferred: Vec<_> = fixes.iter().filter(|f| f["preferred"] == true).collect();
        assert_eq!(preferred.len(), 1, "{fixes:?}");
        preferred[0]
    }

    #[test]
    fn fixes_misspelled_functions() {
        let session = session("");
        let text = "#bxo[Hi]";
        let fixes = fixes_for(&session, text, "unknown variable: bxo");
        let fix = preferred(&fixes);
        assert_eq!(fix["title"], "Change to `box`");
        assert_eq!(fix["kind"], "spelling");
        assert_eq!(applied(text, fix), "#box[Hi]");
    }

    #[test]
    fn fixes_misspelled_local_bindings_and_hyphens() {
        let session = session("");
        let text = "#let total = 1\n#totla";
        let fixes = fixes_for(&session, text, "unknown variable: totla");
        assert_eq!(applied(text, preferred(&fixes)), "#let total = 1\n#total");
        let text = "#let a = 2\n#let b = 3\n#(a-b)";
        let fixes = fixes_for(&session, text, "unknown variable: a-b");
        let minus = fixes.iter().find(|f| f["kind"] == "subtraction").unwrap();
        assert!(applied(text, minus).ends_with("#(a - b)"));
    }

    #[test]
    fn fixes_unknown_math_identifiers() {
        let session = session("");
        let text = "$ abc $";
        let fixes = fixes_for(&session, text, "unknown variable: abc");
        let kinds: Vec<_> = fixes.iter().map(|f| f["kind"].as_str().unwrap()).collect();
        assert!(kinds.contains(&"separateLetters") && kinds.contains(&"quoteText"), "{kinds:?}");
        let letters = fixes.iter().find(|f| f["kind"] == "separateLetters").unwrap();
        assert_eq!(applied(text, letters), "$ a b c $");
        let text = "$ x + auto $";
        let fixes = fixes_for(&session, text, "unknown variable: auto");
        assert_eq!(applied(text, preferred(&fixes)), "$ x + #auto $");
    }

    #[test]
    fn fixes_unknown_fonts_with_the_closest_installed_family() {
        let session = session("");
        let text = "#set text(font: (\"Libertinus Serf\", \"DejaVu Sans Mono\"))\nHi";
        let fixes = fixes_for(&session, text, "unknown font family: libertinus serf");
        assert_eq!(applied(text, preferred(&fixes)), "#set text(font: (\"Libertinus Serif\", \"DejaVu Sans Mono\"))\nHi");
    }

    #[test]
    fn fixes_references_to_missing_labels_from_the_last_layout() {
        let session = session("");
        let good = "#set heading(numbering: \"1.\")\n= Intro <intro>\nSee @intro.";
        set(&session, good);
        assert_eq!(compile(&session)["status"], "ok");
        let text = "#set heading(numbering: \"1.\")\n= Intro <intro>\nSee @intor.";
        let fixes = fixes_for(&session, text, "label `<intor>` does not exist");
        assert_eq!(applied(text, preferred(&fixes)), good);
    }

    #[test]
    fn fixes_misspelled_named_arguments() {
        let session = session("");
        let text = "#rect(widht: 1cm)";
        let fixes = fixes_for(&session, text, "unexpected argument: widht");
        assert_eq!(applied(text, preferred(&fixes)), "#rect(width: 1cm)");
    }

    #[test]
    fn fixes_hinted_mistakes() {
        let session = session("");
        let text = "#text(size: 12)[x]";
        let fixes = fixes_for(&session, text, "expected");
        assert_eq!(applied(text, preferred(&fixes)), "#text(size: 12pt)[x]");
        let text = "#counter(page).get()";
        let fixes = fixes_for(&session, text, "can only be used when context is known");
        assert_eq!(applied(text, preferred(&fixes)), "#context counter(page).get()");
        let text = "#if true && true [x]";
        let fixes = fixes_for(&session, text, "`&&` is not valid in code");
        assert_eq!(applied(text, preferred(&fixes)), "#if true and true [x]");
        let text = "#{ let x = #1 }";
        let fixes = fixes_for(&session, text, "the character `#` is not valid in code");
        assert_eq!(applied(text, preferred(&fixes)), "#{ let x = 1 }");
    }

    #[test]
    fn stale_diagnostics_yield_no_fixes() {
        let session = session("#bxo[Hi]");
        let stale = json!({ "kind": "fixes", "path": "main.typ", "start": 1, "end": 4, "message": "unknown variable: zzz", "hints": [] });
        assert_eq!(query(&session, stale), json!([]));
        let outside = json!({ "kind": "fixes", "path": "main.typ", "start": 2, "end": 99, "message": "unknown variable: bxo", "hints": [] });
        assert_eq!(query(&session, outside), json!([]));
    }

    #[test]
    fn lists_labels_and_bibliography_keys_of_the_last_layout() {
        let session = session("= Intro <intro>\n#figure([x], caption: [A *bold* cat]) <cat>\n= Again <intro>");
        assert_eq!(query(&session, json!({ "kind": "labels" })), json!([]), "no layout yet");
        assert_eq!(compile(&session)["status"], "ok");
        let labels = query(&session, json!({ "kind": "labels" }));
        assert_eq!(labels, json!([
            { "name": "intro", "detail": "Intro", "bibliography": false },
            { "name": "cat", "detail": "A bold cat", "bibliography": false },
        ]));
    }

    #[test]
    fn exports_svg_pages_from_the_last_layout() {
        let session = session("#set page(width: 4cm, height: 3cm)\nOne#pagebreak()Two");
        assert_eq!(query(&session, json!({ "kind": "svg" })), Json::Null, "no layout yet");
        assert_eq!(compile(&session)["status"], "ok");
        let pages = query(&session, json!({ "kind": "svg" }));
        let pages = pages.as_array().unwrap();
        assert_eq!(pages.len(), 2);
        for page in pages {
            let svg = page.as_str().unwrap();
            assert!(svg.starts_with("<svg") && svg.contains("viewBox=\"0 0 113.385826772 85.039370079\""), "{svg}");
        }
        let second = query(&session, json!({ "kind": "svg", "page": 2 }));
        assert_eq!(&second, &pages[1]);
        let merged = query(&session, json!({ "kind": "svg", "merged": true, "gap": 10 }));
        assert!(merged.as_str().unwrap().contains("viewBox=\"0 0 113.385826772 180.078740157\""), "{merged}");
        for bad in [json!({ "kind": "svg", "page": 0 }), json!({ "kind": "svg", "page": 3 }), json!({ "kind": "svg", "merged": true, "gap": -1 })] {
            let output = metadata(&session.query(&serde_json::to_vec(&bad).unwrap()));
            assert_eq!(output["status"], "error", "{bad}");
        }
    }
}
