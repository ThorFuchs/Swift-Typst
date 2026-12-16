//! One-click fixes for diagnostics.
//!
//! Typst explains many errors with hints but never says which text to change,
//! and typst-ide has no code actions. This module turns a diagnostic (its
//! message, hints and range, as the session reported them) into concrete
//! edits, using the syntax tree, the world's fonts, the last laid-out
//! document's labels and the names in scope at the error.
//!
//! Fixes are recomputed from the current sources on every request, so a
//! diagnostic from an older compile yields no fix rather than a wrong one
//! when its text has changed.

use serde::{Deserialize, Serialize};
use typst::{
    World,
    foundations::Value,
    syntax::{LinkedNode, Side, Source, SyntaxKind, ast},
};
use typst_ide::CompletionKind;
use typst_layout::PagedDocument;
use crate::world::MemoryWorld;

/// The diagnostic to fix, as reported by a compile.
#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct FixRequest {
    pub path: String,
    pub start: usize,
    pub end: usize,
    pub message: String,
    #[serde(default)]
    pub hints: Vec<String>,
}

#[derive(Serialize, Debug, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct Fix {
    /// What the fix does, for a menu (English; apps may localize by `kind`).
    pub title: String,
    /// What kind of fix this is; stable for apps that localize titles.
    pub kind: &'static str,
    /// The fix most likely meant; at most one per request.
    pub preferred: bool,
    pub edits: Vec<Edit>,
}

#[derive(Serialize, Debug, PartialEq)]
pub struct Edit {
    pub path: String,
    pub start: usize,
    pub end: usize,
    pub text: String,
}

/// How many spelling suggestions a fix list offers at most.
const SUGGESTIONS: usize = 3;

pub fn fixes(world: &MemoryWorld, document: Option<&PagedDocument>, request: &FixRequest) -> Result<Vec<Fix>, String> {
    let source = world.project_source(&request.path)?;
    let text = source.text();
    if request.start > request.end || request.end > text.len()
        || !text.is_char_boundary(request.start) || !text.is_char_boundary(request.end) {
        return Ok(vec![]);
    }
    let mut out = Fixes { path: &request.path, list: vec![] };
    let message = request.message.as_str();
    let hinted = |needle: &str| request.hints.iter().any(|h| h.contains(needle));

    if let Some(name) = message.strip_prefix("unknown variable: ") {
        unknown_variable(world, document, &source, request, name, &mut out, &hinted);
    } else if let Some(family) = message.strip_prefix("unknown font family: ") {
        unknown_font(world, &source, request, family, &mut out);
    } else if let Some(rest) = message.strip_prefix("label `<") {
        if let Some(label) = rest.strip_suffix(">` does not exist in the document") {
            unknown_label(document, &source, request, label, &mut out);
        }
    } else if let Some(name) = message.strip_prefix("unexpected argument: ") {
        unexpected_argument(world, &source, request, name, &mut out);
    }

    let range = request.start..request.end;
    let snippet = &text[range.clone()];
    if hinted("a length needs a unit") && is_number(snippet) {
        out.push(format!("Add unit: {snippet}pt"), "addUnit", true, range.clone(), format!("{snippet}pt"));
        out.push(format!("Add unit: {snippet}em"), "addUnit", false, range.clone(), format!("{snippet}em"));
    }
    if hinted("try wrapping this in a `context` expression") {
        out.push("Wrap in `context`".into(), "wrapInContext", true, request.start..request.start, "context ".into());
    }
    if hinted("try removing the `#`")
        && let Some(hash) = text[..request.end].rfind('#').filter(|&i| i + 1 >= request.start) {
        out.push("Remove `#`".into(), "removeHash", true, hash..hash + 1, String::new());
    }
    if hinted("try escaping the preceding hash") && request.start > 0
        && let Some(hash) = text[..request.start].rfind('#').filter(|&i| i + 1 == request.start) {
        out.push("Escape the hash: `\\#`".into(), "escapeHash", true, hash..hash, "\\".into());
    }
    match snippet {
        "!" if message.contains("is not valid in code") => {
            out.push("Replace with `not`".into(), "replaceOperator", true, range.clone(), "not ".into());
            out.push("Replace with `!=`".into(), "replaceOperator", false, range.clone(), "!=".into());
        }
        "&&" => out.push("Replace with `and`".into(), "replaceOperator", true, range.clone(), "and".into()),
        "||" => out.push("Replace with `or`".into(), "replaceOperator", true, range.clone(), "or".into()),
        "~=" => out.push("Replace with `!=`".into(), "replaceOperator", true, range.clone(), "!=".into()),
        _ => {}
    }
    Ok(out.finish())
}

struct Fixes<'a> { path: &'a str, list: Vec<Fix> }

impl Fixes<'_> {
    fn push(&mut self, title: String, kind: &'static str, preferred: bool, range: std::ops::Range<usize>, text: String) {
        if self.list.iter().any(|f| f.edits.len() == 1 && f.edits[0].start == range.start && f.edits[0].end == range.end && f.edits[0].text == text) {
            return;
        }
        let edit = Edit { path: self.path.to_string(), start: range.start, end: range.end, text };
        self.list.push(Fix { title, kind, preferred, edits: vec![edit] });
    }

    /// Keeps at most one preferred fix: the first.
    fn finish(mut self) -> Vec<Fix> {
        let mut seen = false;
        for fix in &mut self.list {
            if fix.preferred && seen { fix.preferred = false; }
            seen |= fix.preferred;
        }
        self.list
    }
}

fn is_number(text: &str) -> bool {
    !text.is_empty() && text.parse::<f64>().is_ok() && text.chars().all(|c| c.is_ascii_digit() || c == '.')
}

/// The leaf at the diagnostic's start whose text is `name`, if the source
/// still holds it there.
fn leaf_named<'a>(root: &'a LinkedNode<'a>, request: &FixRequest, name: &str) -> Option<LinkedNode<'a>> {
    let leaf = root.leaf_at(request.start + 1, Side::Before)?;
    (leaf.offset() == request.start && leaf.get().leaf_text() == name).then_some(leaf)
}

fn in_math(node: &LinkedNode) -> bool {
    let mut current = node.parent();
    while let Some(parent) = current {
        match parent.kind() {
            SyntaxKind::Equation | SyntaxKind::Math => return true,
            SyntaxKind::Markup | SyntaxKind::Code | SyntaxKind::CodeBlock | SyntaxKind::ContentBlock => return false,
            _ => current = parent.parent(),
        }
    }
    false
}

fn unknown_variable(
    world: &MemoryWorld, document: Option<&PagedDocument>, source: &Source, request: &FixRequest, name: &str,
    out: &mut Fixes, hinted: &dyn Fn(&str) -> bool,
) {
    let root = LinkedNode::new(source.root());
    let Some(leaf) = leaf_named(&root, request, name) else { return };
    let range = leaf.range();
    let math = matches!(leaf.kind(), SyntaxKind::MathIdent) || in_math(&leaf);

    // Spelling: names in scope at the error, closest first.
    let mut names: Vec<String> = typst_ide::autocomplete(world, document, source, range.end, true)
        .map(|(_, items)| items.into_iter()
            .filter(|item| matches!(item.kind, CompletionKind::Func | CompletionKind::Type | CompletionKind::Constant | CompletionKind::Param | CompletionKind::Symbol(_)))
            .map(|item| item.label.to_string())
            .collect())
        .unwrap_or_default();
    names.retain(|candidate| is_identifier(candidate));
    for (i, candidate) in closest(name, names.iter().map(String::as_str)).into_iter().enumerate() {
        out.push(format!("Change to `{candidate}`"), "spelling", i == 0, range.clone(), candidate.to_string());
    }

    if name.contains('-') && hinted("subtraction") {
        out.push("Add spaces around the minus".into(), "subtraction", false, range.clone(), name.replace('-', " - "));
    }
    if math {
        if hinted("try adding a hash before it") || hinted("you can add a hash") {
            out.push(format!("Use code: `#{name}`"), "addHash", true, range.start..range.start, "#".into());
        }
        if hinted("by using the `std` module") {
            out.push(format!("Use `std.{name}`"), "useStd", false, range.start..range.start, "std.".into());
        }
        if hinted("adding spaces between each letter") {
            let spaced: String = name.chars().flat_map(|c| [' ', c]).skip(1).collect();
            out.push(format!("Separate letters: `{spaced}`"), "separateLetters", false, range.clone(), spaced);
        }
        if hinted("try placing it in quotes") {
            out.push(format!("Show as text: `\"{name}\"`"), "quoteText", false, range.clone(), format!("\"{name}\""));
        }
    }
}

fn is_identifier(text: &str) -> bool {
    typst::syntax::is_ident(text)
}

fn unknown_font(world: &MemoryWorld, source: &Source, request: &FixRequest, family: &str, out: &mut Fixes) {
    // The warning spans the whole font list; fix the string naming this family.
    let text = source.text();
    let root = LinkedNode::new(source.root());
    let Some(node) = covering(&root, request.start, request.end) else { return };
    let strings = strings_in(&node);
    let Some(string) = strings.iter().find(|s| s.1.eq_ignore_ascii_case(family)) else { return };
    let inner = string.0.start + 1..string.0.end - 1;
    if text.get(inner.clone()).is_none() { return }
    let book = world.book();
    let families: Vec<&str> = book.families().map(|(name, _)| name).collect();
    for (i, candidate) in closest_ignoring_case(family, families.iter().copied()).into_iter().enumerate() {
        out.push(format!("Use font “{candidate}”"), "font", i == 0, inner.clone(), candidate.to_string());
    }
}

/// The innermost node spanning `start..end`.
fn covering<'a>(root: &'a LinkedNode<'a>, start: usize, end: usize) -> Option<LinkedNode<'a>> {
    let mut node = root.leaf_at(start + 1, Side::Before).or_else(|| root.leaf_at(start, Side::After))?;
    while node.offset() > start || node.offset() + node.len() < end {
        node = node.parent()?.clone();
    }
    Some(node)
}

/// String literals in or at a node: (range including quotes, value).
fn strings_in(node: &LinkedNode) -> Vec<(std::ops::Range<usize>, String)> {
    let mut out = vec![];
    if let Some(string) = node.cast::<ast::Str>() {
        out.push((node.range(), string.get().to_string()));
    }
    for child in node.children() {
        out.extend(strings_in(&child));
    }
    out
}

fn unknown_label(document: Option<&PagedDocument>, source: &Source, request: &FixRequest, label: &str, out: &mut Fixes) {
    let Some(document) = document else { return };
    let text = source.text();
    let snippet = &text[request.start..request.end];
    // `@intro`, `<intro>` or `label("intro")`: replace the name itself.
    let Some(at) = snippet.find(label) else { return };
    let range = request.start + at..request.start + at + label.len();
    let (labels, _) = typst_ide::analyze_labels(document);
    let names: Vec<String> = labels.iter().map(|(l, _)| l.resolve().to_string()).collect();
    for (i, candidate) in closest(label, names.iter().map(String::as_str)).into_iter().enumerate() {
        out.push(format!("Change to `{candidate}`"), "label", i == 0, range.clone(), candidate.to_string());
    }
}

fn unexpected_argument(world: &MemoryWorld, source: &Source, request: &FixRequest, name: &str, out: &mut Fixes) {
    let root = LinkedNode::new(source.root());
    let Some(leaf) = leaf_named(&root, request, name) else { return };
    let Some(named) = leaf.parent().filter(|p| p.kind() == SyntaxKind::Named) else { return };
    let Some(call) = named.parent().filter(|p| p.kind() == SyntaxKind::Args).and_then(|args| args.parent().cloned()) else { return };
    let Some(callee) = call.cast::<ast::FuncCall>().map(|c| c.callee()) else { return };
    let Some(callee) = call.find(typst::syntax::ast::AstNode::span(callee)) else { return };
    let Some(Value::Func(func)) = typst_ide::analyze_expr(world, &callee).into_iter().map(|(v, _)| v).next() else { return };
    let names: Vec<String> = func.params().filter(|p| p.named()).filter_map(|p| p.name().map(str::to_string)).collect();
    for (i, candidate) in closest(name, names.iter().map(String::as_str)).into_iter().enumerate() {
        out.push(format!("Change to `{candidate}`"), "argument", i == 0, leaf.range(), candidate.to_string());
    }
}

/// Up to `SUGGESTIONS` candidates within a small edit distance, closest first.
fn closest<'a>(target: &str, candidates: impl Iterator<Item = &'a str>) -> Vec<&'a str> {
    rank(target, candidates, distance)
}

fn closest_ignoring_case<'a>(target: &str, candidates: impl Iterator<Item = &'a str>) -> Vec<&'a str> {
    rank(target, candidates, |a, b| distance(&a.to_lowercase(), &b.to_lowercase()))
}

fn rank<'a>(target: &str, candidates: impl Iterator<Item = &'a str>, metric: impl Fn(&str, &str) -> usize) -> Vec<&'a str> {
    let limit = (target.chars().count() / 3).max(1);
    let mut scored: Vec<(usize, &str)> = candidates
        .filter(|c| *c != target)
        .map(|c| (metric(target, c), c))
        .filter(|(d, _)| *d <= limit)
        .collect();
    scored.sort();
    scored.dedup_by(|a, b| a.1 == b.1);
    scored.into_iter().take(SUGGESTIONS).map(|(_, c)| c).collect()
}

/// Optimal string alignment distance: insertions, deletions, substitutions
/// and swaps of neighbours each cost one.
fn distance(a: &str, b: &str) -> usize {
    let a: Vec<char> = a.chars().collect();
    let b: Vec<char> = b.chars().collect();
    let mut d = vec![vec![0usize; b.len() + 1]; a.len() + 1];
    for (i, row) in d.iter_mut().enumerate() { row[0] = i; }
    for (j, cell) in d[0].iter_mut().enumerate() { *cell = j; }
    for i in 1..=a.len() {
        for j in 1..=b.len() {
            let cost = usize::from(a[i - 1] != b[j - 1]);
            d[i][j] = (d[i - 1][j] + 1).min(d[i][j - 1] + 1).min(d[i - 1][j - 1] + cost);
            if i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1] {
                d[i][j] = d[i][j].min(d[i - 2][j - 2] + 1);
            }
        }
    }
    d[a.len()][b.len()]
}

#[cfg(test)]
mod tests {
    use super::distance;

    #[test]
    fn distance_counts_swaps_once() {
        assert_eq!(distance("bxo", "box"), 1);
        assert_eq!(distance("heading", "heding"), 1);
        assert_eq!(distance("rect", "rect"), 0);
        assert_eq!(distance("", "abc"), 3);
    }
}
