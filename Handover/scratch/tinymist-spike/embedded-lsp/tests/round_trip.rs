use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};
use serde_json::{Value, json};

fn frame(v: Value) -> Vec<u8> {
    let body = serde_json::to_vec(&v).unwrap();
    let mut out = format!("Content-Length: {}\r\n\r\n", body.len()).into_bytes();
    out.extend(body);
    out
}

fn messages(raw: &[u8]) -> Vec<Value> {
    let mut out = vec![];
    let mut rest = raw;
    while let Some(i) = rest.windows(4).position(|w| w == b"\r\n\r\n") {
        let header = std::str::from_utf8(&rest[..i]).unwrap();
        let len: usize = header.lines().find_map(|l| l.strip_prefix("Content-Length: ")).unwrap().trim().parse().unwrap();
        let start = i + 4;
        if rest.len() < start + len { break; }
        out.push(serde_json::from_slice(&rest[start..start + len]).unwrap());
        rest = &rest[start + len..];
    }
    out
}

fn wait_for(buf: &Arc<Mutex<Vec<u8>>>, pred: impl Fn(&Value) -> bool) -> Value {
    let deadline = Instant::now() + Duration::from_secs(60);
    loop {
        if let Some(m) = messages(&buf.lock().unwrap()).into_iter().find(|m| pred(m)) { return m; }
        assert!(Instant::now() < deadline, "timeout; got {:?}", messages(&buf.lock().unwrap()));
        std::thread::sleep(Duration::from_millis(20));
    }
}

#[test]
fn completion_and_diagnostics_in_process() {
    let buf = Arc::new(Mutex::new(Vec::new()));
    let sink = buf.clone();
    let input = embedded_lsp::start(move |b| sink.lock().unwrap().extend_from_slice(b));
    let uri = "untitled:/main.typ";
    input.send(frame(json!({"jsonrpc":"2.0","id":1,"method":"initialize","params":{
        "processId":null,"rootUri":null,"capabilities":{"textDocument":{"completion":{"completionItem":{"snippetSupport":true}}}}}}))).unwrap();
    let init = wait_for(&buf, |m| m["id"] == 1);
    assert!(init["result"]["capabilities"]["completionProvider"].is_object(), "{init}");
    input.send(frame(json!({"jsonrpc":"2.0","method":"initialized","params":{}}))).unwrap();
    let text = "#let greeting = [Hello]\n#gree\n#undefined-thing\n";
    input.send(frame(json!({"jsonrpc":"2.0","method":"textDocument/didOpen","params":{
        "textDocument":{"uri":uri,"languageId":"typst","version":1,"text":text}}}))).unwrap();
    input.send(frame(json!({"jsonrpc":"2.0","id":2,"method":"textDocument/completion","params":{
        "textDocument":{"uri":uri},"position":{"line":1,"character":5}}}))).unwrap();
    let completion = wait_for(&buf, |m| m["id"] == 2);
    let items = completion["result"].as_array().cloned()
        .or_else(|| completion["result"]["items"].as_array().cloned()).unwrap_or_default();
    let labels: Vec<_> = items.iter().filter_map(|i| i["label"].as_str()).collect();
    println!("completion labels: {:?}", &labels[..labels.len().min(10)]);
    assert!(labels.contains(&"greeting"), "{completion}");
    input.send(frame(json!({"jsonrpc":"2.0","id":3,"method":"textDocument/hover","params":{
        "textDocument":{"uri":uri},"position":{"line":0,"character":7}}}))).unwrap();
    let hover = wait_for(&buf, |m| m["id"] == 3);
    println!("hover: {}", hover["result"]);
    let diag = wait_for(&buf, |m| m["method"] == "textDocument/publishDiagnostics"
        && m["params"]["diagnostics"].as_array().is_some_and(|d| !d.is_empty()));
    println!("diagnostics: {}", diag["params"]["diagnostics"]);
    input.send(frame(json!({"jsonrpc":"2.0","id":4,"method":"shutdown","params":null}))).unwrap();
    wait_for(&buf, |m| m["id"] == 4);
    input.send(frame(json!({"jsonrpc":"2.0","method":"exit","params":null}))).unwrap();
}
