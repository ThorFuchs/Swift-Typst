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
    syntax::{LinkedNode, Side, Source, SyntaxKind, Tag, highlight},
};
use typst_ide::{Completion, CompletionKind, Definition, Jump, Tooltip};
use typst_layout::PagedDocument;
use crate::{
    CompileResult, Cancellation, PDFOptions, Request, compile_world, configuration_error, labels, pdf_options,
    fonts::FontSet, world::{MemoryWorld, display_id},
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
}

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
    })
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
}
