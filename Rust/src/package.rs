//! Unpacks a Typst package archive (`.tar.gz`, as served by Typst Universe)
//! in memory. No file system or network access: callers fetch and store.
//!
//! The reader accepts regular files and directories in ustar, GNU long-name
//! and PAX archives and rejects everything else (links, devices, FIFOs).
//! Paths follow the same rules as project paths, sizes are bounded, and the
//! `typst.toml` manifest must match the requested package.

use std::{collections::HashSet, io::Read, str::FromStr};
use serde::{Deserialize, Serialize};
use serde_json::json;
use typst::syntax::package::{PackageManifest, PackageSpec, PackageVersion};
use crate::{CompileResult, sha256, world};

/// Limits for one archive. Defaults fit every Universe package by a wide
/// margin (the largest is a few megabytes).
#[derive(Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct Limits {
    pub max_files: usize,
    pub max_bytes: usize,
    /// Maximum ratio of unpacked to packed bytes once past 1 MiB.
    pub max_ratio: usize,
}

impl Default for Limits {
    fn default() -> Self { Self { max_files: 4096, max_bytes: 128 << 20, max_ratio: 100 } }
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct Request {
    spec: String,
    #[serde(default)]
    limits: Limits,
}

/// Why an archive was rejected; mirrored by `TypstPackageArchive.Error` in Swift.
#[derive(Debug, PartialEq)]
pub enum Failure {
    InvalidRequest(String),
    TooLarge(String),
    InvalidArchive(String),
    ManifestMismatch(String),
    IncompatibleCompiler(String),
}

impl Failure {
    fn parts(&self) -> (&'static str, &str) {
        match self {
            Self::InvalidRequest(m) => ("invalidRequest", m),
            Self::TooLarge(m) => ("tooLarge", m),
            Self::InvalidArchive(m) => ("invalidArchive", m),
            Self::ManifestMismatch(m) => ("manifestMismatch", m),
            Self::IncompatibleCompiler(m) => ("incompatibleCompiler", m),
        }
    }
}

pub struct Unpacked {
    pub manifest: PackageManifest,
    pub files: Vec<(String, Vec<u8>)>,
    pub sha256: [u8; 32],
}

const BLOCK: usize = 512;
const SMALL: usize = 1 << 20;

fn invalid(message: impl Into<String>) -> Failure { Failure::InvalidArchive(message.into()) }

/// Decompresses with a bound derived from the limits and the packed size.
fn inflate(archive: &[u8], limits: &Limits) -> Result<Vec<u8>, Failure> {
    let bound = limits.max_bytes.min(SMALL.max(archive.len().saturating_mul(limits.max_ratio)));
    let mut output = Vec::new();
    flate2::read::GzDecoder::new(archive)
        .take(bound as u64 + 1)
        .read_to_end(&mut output)
        .map_err(|e| invalid(format!("not a gzip archive: {e}")))?;
    if output.len() > bound {
        return Err(Failure::TooLarge(format!("unpacked archive exceeds {bound} bytes")));
    }
    Ok(output)
}

fn field(header: &[u8], range: std::ops::Range<usize>) -> &[u8] {
    let raw = &header[range];
    &raw[..raw.iter().position(|&b| b == 0).unwrap_or(raw.len())]
}

fn octal(header: &[u8], range: std::ops::Range<usize>) -> Result<usize, Failure> {
    let raw = &header[range];
    if raw.first().is_some_and(|b| b & 0x80 != 0) { return Err(invalid("base-256 sizes are not supported")); }
    let text = std::str::from_utf8(raw).map_err(|_| invalid("invalid octal field"))?;
    let text = text.trim_matches(|c| c == ' ' || c == '\0');
    if text.is_empty() { return Ok(0); }
    usize::from_str_radix(text, 8).map_err(|_| invalid(format!("invalid octal field {text:?}")))
}

fn checksum_ok(header: &[u8]) -> Result<bool, Failure> {
    let expected = octal(header, 148..156)?;
    let sum: usize = header.iter().enumerate()
        .map(|(i, &b)| if (148..156).contains(&i) { b' ' as usize } else { b as usize })
        .sum();
    Ok(sum == expected)
}

/// Reads `path=` and `size=` records of a PAX extended header.
fn pax(data: &[u8]) -> Result<(Option<String>, Option<usize>), Failure> {
    let (mut path, mut size, mut rest) = (None, None, data);
    while !rest.is_empty() {
        let space = rest.iter().position(|&b| b == b' ').ok_or_else(|| invalid("malformed PAX record"))?;
        let length: usize = std::str::from_utf8(&rest[..space]).ok().and_then(|s| s.parse().ok())
            .ok_or_else(|| invalid("malformed PAX record length"))?;
        if length <= space + 1 || length > rest.len() || rest[length - 1] != b'\n' { return Err(invalid("malformed PAX record")); }
        let record = &rest[space + 1..length - 1];
        let equals = record.iter().position(|&b| b == b'=').ok_or_else(|| invalid("malformed PAX record"))?;
        let (key, value) = (&record[..equals], &record[equals + 1..]);
        let text = || std::str::from_utf8(value).map(str::to_owned).map_err(|_| invalid("PAX value is not UTF-8"));
        match key {
            b"path" => path = Some(text()?),
            b"size" => size = Some(text()?.parse().map_err(|_| invalid("invalid PAX size"))?),
            b"linkpath" => return Err(invalid("links are not allowed")),
            _ => {}
        }
        rest = &rest[length..];
    }
    Ok((path, size))
}

fn normalize(raw: &str) -> Result<Option<String>, Failure> {
    let trimmed = raw.strip_prefix("./").unwrap_or(raw).trim_end_matches('/');
    if trimmed.is_empty() || trimmed == "." { return Ok(None); }
    world::validate_path(trimmed).map_err(|_| invalid(format!("unsafe path in archive: {raw:?}")))?;
    Ok(Some(trimmed.to_owned()))
}

/// Lists the regular files of an uncompressed tar stream.
pub fn read_tar(tar: &[u8], limits: &Limits) -> Result<Vec<(String, Vec<u8>)>, Failure> {
    let mut files = Vec::new();
    let mut seen = HashSet::new();
    let (mut offset, mut total) = (0usize, 0usize);
    let (mut next_path, mut next_size): (Option<String>, Option<usize>) = (None, None);
    loop {
        let header = tar.get(offset..offset + BLOCK).ok_or_else(|| invalid("archive ends inside a header"))?;
        if header.iter().all(|&b| b == 0) { break; }
        if !checksum_ok(header)? { return Err(invalid("header checksum mismatch")); }
        let kind = header[156];
        let size = match next_size.take() { Some(size) => size, None => octal(header, 124..136)? };
        let start = offset + BLOCK;
        let end = start.checked_add(size).ok_or_else(|| invalid("entry size overflow"))?;
        let data = tar.get(start..end).ok_or_else(|| invalid("archive ends inside an entry"))?;
        offset = start + size.div_ceil(BLOCK) * BLOCK;
        match kind {
            b'x' => { let (path, size) = pax(data)?; next_path = path; next_size = size; continue }
            b'g' => continue,
            b'L' => { next_path = Some(String::from_utf8(field(data, 0..data.len()).to_vec()).map_err(|_| invalid("long name is not UTF-8"))?); continue }
            b'0' | 0 | b'7' | b'5' => {}
            b'1' | b'2' | b'K' => return Err(invalid("links are not allowed")),
            other => return Err(invalid(format!("unsupported entry type {:?}", other as char))),
        }
        let name = match next_path.take() {
            Some(path) => path,
            None => {
                let name = std::str::from_utf8(field(header, 0..100)).map_err(|_| invalid("name is not UTF-8"))?;
                let ustar = &header[257..262] == b"ustar";
                let prefix = if ustar { std::str::from_utf8(field(header, 345..500)).map_err(|_| invalid("prefix is not UTF-8"))? } else { "" };
                if prefix.is_empty() { name.to_owned() } else { format!("{prefix}/{name}") }
            }
        };
        let Some(path) = normalize(&name)? else { continue };
        if kind == b'5' { continue }
        if !seen.insert(path.clone()) { return Err(invalid(format!("duplicate path in archive: {path}"))); }
        if files.len() == limits.max_files { return Err(Failure::TooLarge(format!("archive has more than {} files", limits.max_files))); }
        total += size;
        if total > limits.max_bytes { return Err(Failure::TooLarge(format!("files exceed {} bytes", limits.max_bytes))); }
        files.push((path, data.to_vec()));
    }
    files.sort_by(|a, b| a.0.cmp(&b.0));
    Ok(files)
}

/// Unpacks and checks a package archive for `spec`.
pub fn unpack(spec: &str, archive: &[u8], limits: &Limits) -> Result<Unpacked, Failure> {
    let spec = PackageSpec::from_str(spec).map_err(|e| Failure::InvalidRequest(format!("invalid package {spec:?}: {e}")))?;
    let sha256 = sha256::digest(archive);
    let files = read_tar(&inflate(archive, limits)?, limits)?;
    let toml = files.iter().find(|(path, _)| path == "typst.toml").ok_or_else(|| invalid("typst.toml is missing"))?;
    let text = std::str::from_utf8(&toml.1).map_err(|_| invalid("typst.toml is not UTF-8"))?;
    let manifest: PackageManifest = toml::from_str(text).map_err(|e| invalid(format!("invalid typst.toml: {}", e.message())))?;
    if let Some(required) = manifest.package.compiler && !PackageVersion::compiler().matches_ge(&required) {
        return Err(Failure::IncompatibleCompiler(format!(
            "package requires Typst {required} or newer (current version is {})", PackageVersion::compiler())));
    }
    manifest.validate(&spec).map_err(|e| Failure::ManifestMismatch(e.to_string()))?;
    let entrypoint = manifest.package.entrypoint.as_str();
    let entrypoint = entrypoint.strip_prefix("./").unwrap_or(entrypoint);
    if !files.iter().any(|(path, _)| path == entrypoint) {
        return Err(Failure::ManifestMismatch(format!("entrypoint {entrypoint} is missing")));
    }
    Ok(Unpacked { manifest, files, sha256 })
}

fn hex(bytes: &[u8]) -> String { bytes.iter().map(|b| format!("{b:02x}")).collect() }

#[derive(Serialize)]
struct FileRange<'a> { path: &'a str, offset: usize, length: usize }

/// Runs `unpack` for a JSON request. The metadata lists the files as ranges
/// of the result's data buffer.
pub fn unpack_request(request: &[u8], archive: &[u8]) -> CompileResult {
    let outcome = serde_json::from_slice::<Request>(request)
        .map_err(|e| Failure::InvalidRequest(e.to_string()))
        .and_then(|request| unpack(&request.spec, archive, &request.limits));
    let (metadata, data) = match outcome {
        Ok(unpacked) => {
            let mut data = Vec::with_capacity(unpacked.files.iter().map(|f| f.1.len()).sum());
            let mut ranges = Vec::with_capacity(unpacked.files.len());
            for (path, bytes) in &unpacked.files {
                ranges.push(FileRange { path, offset: data.len(), length: bytes.len() });
                data.extend_from_slice(bytes);
            }
            (json!({
                "status": "ok",
                "sha256": hex(&unpacked.sha256),
                "package": unpacked.manifest.package,
                "template": unpacked.manifest.template,
                "files": ranges,
            }), data)
        }
        Err(failure) => {
            let (reason, message) = failure.parts();
            (json!({ "status": "error", "reason": reason, "message": message }), vec![])
        }
    };
    CompileResult { pdf: data, metadata: serde_json::to_vec(&metadata).unwrap_or_else(|_| b"{\"status\":\"bridgeError\"}".to_vec()) }
}

#[cfg(test)]
pub(crate) mod tests {
    use super::*;
    use std::io::Write;

    /// Builds one ustar header plus padded data.
    pub fn entry(name: &str, kind: u8, data: &[u8]) -> Vec<u8> {
        let mut header = [0u8; BLOCK];
        header[..name.len()].copy_from_slice(name.as_bytes());
        header[100..108].copy_from_slice(b"0000644\0");
        header[108..116].copy_from_slice(b"0000000\0");
        header[116..124].copy_from_slice(b"0000000\0");
        header[124..136].copy_from_slice(format!("{:011o}\0", data.len()).as_bytes());
        header[136..148].copy_from_slice(b"00000000000\0");
        header[156] = kind;
        header[257..263].copy_from_slice(b"ustar\0");
        header[263..265].copy_from_slice(b"00");
        header[148..156].copy_from_slice(b"        ");
        let sum: usize = header.iter().map(|&b| b as usize).sum();
        header[148..156].copy_from_slice(format!("{sum:06o}\0 ").as_bytes());
        let mut out = header.to_vec();
        out.extend_from_slice(data);
        out.resize(out.len().div_ceil(BLOCK) * BLOCK, 0);
        out
    }

    pub fn gzip(entries: &[Vec<u8>]) -> Vec<u8> {
        let mut tar: Vec<u8> = entries.concat();
        tar.extend_from_slice(&[0; BLOCK * 2]);
        let mut encoder = flate2::write::GzEncoder::new(Vec::new(), flate2::Compression::default());
        encoder.write_all(&tar).unwrap();
        encoder.finish().unwrap()
    }

    pub fn manifest(name: &str, version: &str, extra: &str) -> Vec<u8> {
        format!("[package]\nname = \"{name}\"\nversion = \"{version}\"\nentrypoint = \"lib.typ\"\nauthors = [\"A\"]\nlicense = \"MIT\"\ndescription = \"Test\"\n{extra}").into_bytes()
    }

    /// A valid archive of `@preview/name:version` exporting `greet`.
    pub fn package(name: &str, version: &str, lib: &str) -> Vec<u8> {
        gzip(&[
            entry("typst.toml", b'0', &manifest(name, version, "")),
            entry("src/", b'5', &[]),
            entry("lib.typ", b'0', lib.as_bytes()),
        ])
    }

    fn fails(archive: &[u8]) -> Failure {
        unpack("@preview/demo:1.0.0", archive, &Limits::default()).err().expect("archive should be rejected")
    }

    #[test]
    fn unpacks_a_valid_package() {
        let archive = package("demo", "1.0.0", "#let greet = [Hi]");
        let unpacked = unpack("@preview/demo:1.0.0", &archive, &Limits::default()).unwrap();
        assert_eq!(unpacked.files.iter().map(|f| f.0.as_str()).collect::<Vec<_>>(), ["lib.typ", "typst.toml"]);
        assert_eq!(unpacked.manifest.package.license.as_deref(), Some("MIT"));
        assert_eq!(unpacked.sha256, sha256::digest(&archive));
    }

    #[test]
    fn reads_pax_and_gnu_long_names() {
        let long = format!("{}/lib.typ", "d".repeat(120));
        let record = format!("path={long}\n");
        let mut length = record.len() + 2;
        while format!("{length} {record}").len() != length { length += 1; }
        let pax_record = format!("{length} {record}");
        let archive = gzip(&[
            entry("typst.toml", b'0', &manifest("demo", "1.0.0", "")),
            entry("lib.typ", b'0', b"x"),
            entry("PaxHeader", b'x', pax_record.as_bytes()),
            entry("ignored", b'0', b"pax"),
            entry("././@LongLink", b'L', format!("{}/b.typ\0", "e".repeat(120)).as_bytes()),
            entry("ignored2", b'0', b"gnu"),
        ]);
        let unpacked = unpack("@preview/demo:1.0.0", &archive, &Limits::default()).unwrap();
        let paths: Vec<_> = unpacked.files.iter().map(|f| f.0.clone()).collect();
        assert!(paths.contains(&long), "{paths:?}");
        assert!(paths.contains(&format!("{}/b.typ", "e".repeat(120))), "{paths:?}");
    }

    #[test]
    fn rejects_unsafe_paths_and_links() {
        for name in ["../evil.typ", "/abs.typ", "a/../../b.typ", "a\\b.typ"] {
            let archive = gzip(&[entry("typst.toml", b'0', &manifest("demo", "1.0.0", "")), entry(name, b'0', b"x")]);
            assert!(matches!(fails(&archive), Failure::InvalidArchive(_)), "{name}");
        }
        for kind in [b'1', b'2', b'3', b'4', b'6'] {
            let archive = gzip(&[entry("typst.toml", b'0', &manifest("demo", "1.0.0", "")), entry("lib.typ", kind, b"")]);
            assert!(matches!(fails(&archive), Failure::InvalidArchive(_)), "{}", kind as char);
        }
        let archive = gzip(&[entry("typst.toml", b'0', &manifest("demo", "1.0.0", "")), entry("lib.typ", b'0', b"a"), entry("./lib.typ", b'0', b"b")]);
        assert!(matches!(fails(&archive), Failure::InvalidArchive(m) if m.contains("duplicate")));
    }

    #[test]
    fn rejects_corrupt_and_truncated_archives() {
        assert!(matches!(fails(b"not gzip"), Failure::InvalidArchive(_)));
        let mut tar = entry("typst.toml", b'0', &manifest("demo", "1.0.0", ""));
        tar[0] ^= 1; // breaks the checksum
        assert!(matches!(fails(&gzip(&[tar])), Failure::InvalidArchive(m) if m.contains("checksum")));
        let mut encoder = flate2::write::GzEncoder::new(Vec::new(), flate2::Compression::default());
        encoder.write_all(&entry("typst.toml", b'0', &manifest("demo", "1.0.0", ""))[..600]).unwrap();
        assert!(matches!(fails(&encoder.finish().unwrap()), Failure::InvalidArchive(_)));
    }

    #[test]
    fn enforces_limits() {
        let bomb = gzip(&[entry("typst.toml", b'0', &manifest("demo", "1.0.0", "")), entry("lib.typ", b'0', &vec![0; 4 << 20])]);
        assert!(matches!(fails(&bomb), Failure::TooLarge(_)), "ratio guard");
        let archive = package("demo", "1.0.0", "x");
        let few = Limits { max_files: 1, ..Limits::default() };
        assert!(matches!(unpack("@preview/demo:1.0.0", &archive, &few), Err(Failure::TooLarge(_))));
        let small = Limits { max_bytes: 64, ..Limits::default() };
        assert!(matches!(unpack("@preview/demo:1.0.0", &archive, &small), Err(Failure::TooLarge(_))));
    }

    #[test]
    fn checks_the_manifest() {
        assert!(matches!(fails(&gzip(&[entry("lib.typ", b'0', b"x")])), Failure::InvalidArchive(m) if m.contains("typst.toml")));
        assert!(matches!(fails(&package("other", "1.0.0", "x")), Failure::ManifestMismatch(_)));
        assert!(matches!(fails(&package("demo", "1.0.1", "x")), Failure::ManifestMismatch(_)));
        let no_entry = gzip(&[entry("typst.toml", b'0', &manifest("demo", "1.0.0", ""))]);
        assert!(matches!(fails(&no_entry), Failure::ManifestMismatch(m) if m.contains("entrypoint")));
        let future = gzip(&[entry("typst.toml", b'0', &manifest("demo", "1.0.0", "compiler = \"99.0.0\"\n")), entry("lib.typ", b'0', b"x")]);
        assert!(matches!(fails(&future), Failure::IncompatibleCompiler(_)));
        assert!(matches!(unpack("not a spec", &package("demo", "1.0.0", "x"), &Limits::default()), Err(Failure::InvalidRequest(_))));
    }

    #[test]
    fn request_reports_ranges_and_reasons() {
        let archive = package("demo", "1.0.0", "#let greet = [Hi]");
        let output = unpack_request(br#"{"spec":"@preview/demo:1.0.0"}"#, &archive);
        let meta: serde_json::Value = serde_json::from_slice(&output.metadata).unwrap();
        assert_eq!(meta["status"], "ok", "{meta}");
        assert_eq!(meta["package"]["name"], "demo");
        assert_eq!(meta["package"]["version"], "1.0.0");
        assert_eq!(meta["sha256"].as_str().unwrap().len(), 64);
        assert!(meta["template"].is_null(), "no [template] section");
        let lib = &meta["files"][0];
        assert_eq!(lib["path"], "lib.typ");
        let (offset, length) = (lib["offset"].as_u64().unwrap() as usize, lib["length"].as_u64().unwrap() as usize);
        assert_eq!(&output.pdf[offset..offset + length], b"#let greet = [Hi]");
        let output = unpack_request(br#"{"spec":"@preview/demo:2.0.0"}"#, &archive);
        let meta: serde_json::Value = serde_json::from_slice(&output.metadata).unwrap();
        assert_eq!(meta["status"], "error");
        assert_eq!(meta["reason"], "manifestMismatch");
    }

    #[test]
    fn request_reports_the_template_section() {
        let extra = "keywords = [\"thesis\"]\ncategories = [\"thesis\"]\n[template]\npath = \"template\"\nentrypoint = \"main.typ\"\nthumbnail = \"thumb.png\"\n";
        let archive = gzip(&[
            entry("typst.toml", b'0', &manifest("demo", "1.0.0", extra)),
            entry("lib.typ", b'0', b"#let x = 1"),
            entry("template/main.typ", b'0', b"#import \"@preview/demo:1.0.0\": x"),
        ]);
        let output = unpack_request(br#"{"spec":"@preview/demo:1.0.0"}"#, &archive);
        let meta: serde_json::Value = serde_json::from_slice(&output.metadata).unwrap();
        assert_eq!(meta["status"], "ok", "{meta}");
        assert_eq!(meta["template"]["path"], "template");
        assert_eq!(meta["template"]["entrypoint"], "main.typ");
        assert_eq!(meta["template"]["thumbnail"], "thumb.png");
        assert_eq!(meta["package"]["categories"][0], "thesis");
        let output = unpack_request(br#"{"spec":"@preview/demo:2.0.0"}"#, &archive);
        let meta: serde_json::Value = serde_json::from_slice(&output.metadata).unwrap();
        assert_eq!(meta["status"], "error");
        assert_eq!(meta["reason"], "manifestMismatch");
    }
}
