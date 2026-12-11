//! Font state that is immutable and therefore shared across compile calls.
//!
//! * The bundled faces are parsed once per process (`bundled()`).
//! * Font files of a `FontSet` are parsed once per distinct content: a
//!   registry keyed by SHA-256 hands out the same parsed faces while any set
//!   (or a running compilation) still holds them. Fonts passed inline in the
//!   request are parsed on every call.
//! * The `FontBook` for a font set, with or without the bundled faces, is built
//!   once per set and shared by every compilation that uses the set.

use std::{
    collections::HashMap,
    sync::{Arc, Mutex, OnceLock, Weak},
};
use typst::{foundations::Bytes, text::{Font, FontBook}, utils::LazyHash};
use crate::sha256;

/// The faces of one supplied or bundled font file.
pub struct FontFile {
    faces: Vec<Font>,
    byte_len: usize,
}

/// The fonts and book handed to a `World`, in search order.
pub struct FontCollection {
    pub fonts: Vec<Font>,
    pub book: LazyHash<FontBook>,
}

impl FontCollection {
    fn new<'a>(files: impl IntoIterator<Item = &'a Arc<FontFile>>) -> Self {
        let fonts: Vec<Font> = files.into_iter().flat_map(|file| file.faces.iter().cloned()).collect();
        let book = LazyHash::new(FontBook::from_fonts(&fonts));
        Self { fonts, book }
    }
}

/// An ordered, immutable list of supplied font files.
pub struct FontSet {
    files: Vec<Arc<FontFile>>,
    digest: [u8; 32],
    byte_len: usize,
    face_count: usize,
    /// Index 0: without bundled faces; index 1: followed by the bundled faces.
    collections: [OnceLock<Arc<FontCollection>>; 2],
}

impl FontSet {
    /// Parses (or reuses) each file. Returns the index of the first file that
    /// contains no readable face on failure.
    pub fn new<'a>(files: impl IntoIterator<Item = &'a [u8]>) -> Result<Self, usize> {
        let mut parsed = Vec::new();
        let mut digests = Vec::new();
        for (index, data) in files.into_iter().enumerate() {
            let (digest, file) = supplied_file(data).ok_or(index)?;
            digests.extend_from_slice(&digest);
            parsed.push(file);
        }
        Ok(Self::from_files(parsed, sha256::digest(&digests)))
    }

    fn from_files(files: Vec<Arc<FontFile>>, digest: [u8; 32]) -> Self {
        Self {
            byte_len: files.iter().map(|f| f.byte_len).sum(),
            face_count: files.iter().map(|f| f.faces.len()).sum(),
            files, digest,
            collections: [OnceLock::new(), OnceLock::new()],
        }
    }

    /// SHA-256 over the concatenated SHA-256 digests of the files, in order.
    pub fn digest(&self) -> [u8; 32] { self.digest }
    pub fn byte_len(&self) -> usize { self.byte_len }
    pub fn face_count(&self) -> usize { self.face_count }

    /// The shared collection for this set, optionally followed by the bundled faces.
    pub fn collection(&self, with_bundled: bool) -> Arc<FontCollection> {
        self.collections[usize::from(with_bundled)].get_or_init(|| {
            let bundled = if with_bundled { bundled_files() } else { &[] };
            Arc::new(FontCollection::new(self.files.iter().chain(bundled)))
        }).clone()
    }
}

/// Builds a collection for one compilation. Font files supplied through the
/// request blob come first, then the font set, then the bundled faces.
pub fn collection(inline: &[&[u8]], set: Option<&FontSet>, with_bundled: bool) -> Result<Arc<FontCollection>, String> {
    if inline.is_empty() {
        return Ok(match set {
            Some(set) => set.collection(with_bundled),
            None if with_bundled => bundled().clone(),
            None => empty().clone(),
        });
    }
    // Inline files are parsed directly, as in 1.0: hashing them on every call
    // would cost more than parsing. `FontSet` is the cached path.
    let mut files = Vec::with_capacity(inline.len());
    for data in inline {
        let faces: Vec<Font> = Font::iter(Bytes::new(data.to_vec())).collect();
        if faces.is_empty() { return Err("a supplied font contains no readable faces".into()); }
        files.push(Arc::new(FontFile { faces, byte_len: data.len() }));
    }
    let set_files = set.map(|s| s.files.as_slice()).unwrap_or_default();
    let bundled = if with_bundled { bundled_files() } else { &[] };
    Ok(Arc::new(FontCollection::new(files.iter().chain(set_files).chain(bundled))))
}

type Registry = Mutex<HashMap<[u8; 32], Weak<FontFile>>>;

fn registry() -> &'static Registry {
    static REGISTRY: OnceLock<Registry> = OnceLock::new();
    REGISTRY.get_or_init(Default::default)
}

/// Returns the parsed faces for `data`, reusing a live parse of identical bytes.
fn supplied_file(data: &[u8]) -> Option<([u8; 32], Arc<FontFile>)> {
    let digest = sha256::digest(data);
    if let Some(file) = registry().lock().unwrap_or_else(|e| e.into_inner()).get(&digest).and_then(Weak::upgrade) {
        return Some((digest, file));
    }
    // Parse outside the lock; a concurrent parse of the same bytes is harmless.
    let faces: Vec<Font> = Font::iter(Bytes::new(data.to_vec())).collect();
    if faces.is_empty() { return None; }
    let file = Arc::new(FontFile { faces, byte_len: data.len() });
    let mut registry = registry().lock().unwrap_or_else(|e| e.into_inner());
    if let Some(existing) = registry.get(&digest).and_then(Weak::upgrade) {
        return Some((digest, existing));
    }
    registry.retain(|_, weak| weak.strong_count() > 0);
    registry.insert(digest, Arc::downgrade(&file));
    Some((digest, file))
}

/// Whether the registry still holds live faces for the digest (for tests).
#[cfg(test)]
fn is_registered(digest: &[u8; 32]) -> bool {
    registry().lock().unwrap().get(digest).is_some_and(|w| w.strong_count() > 0)
}

fn bundled_files() -> &'static [Arc<FontFile>] {
    static FILES: OnceLock<Vec<Arc<FontFile>>> = OnceLock::new();
    FILES.get_or_init(|| {
        // Pinned Libertinus, STIX Two and DejaVu faces. The typst-assets
        // bundled-font feature remains disabled.
        let selected: &[&'static [u8]] = &[
            include_bytes!("../fonts/LibertinusSerif-Regular.otf"),
            include_bytes!("../fonts/LibertinusSerif-Bold.otf"),
            include_bytes!("../fonts/LibertinusSerif-Italic.otf"),
            include_bytes!("../fonts/LibertinusSerif-BoldItalic.otf"),
            include_bytes!("../fonts/LibertinusSerif-Semibold.otf"),
            include_bytes!("../fonts/LibertinusSerif-SemiboldItalic.otf"),
            include_bytes!("../fonts/STIXTwoMath-Regular.otf"),
            include_bytes!("../fonts/STIXTwoText-Regular.otf"),
            include_bytes!("../fonts/STIXTwoText-Italic.otf"),
            include_bytes!("../fonts/STIXTwoText-Bold.otf"),
            include_bytes!("../fonts/STIXTwoText-BoldItalic.otf"),
            include_bytes!("../fonts/DejaVuSansMono-Bold.ttf"),
            include_bytes!("../fonts/DejaVuSansMono-BoldOblique.ttf"),
            include_bytes!("../fonts/DejaVuSansMono-Oblique.ttf"),
            include_bytes!("../fonts/DejaVuSansMono.ttf"),
        ];
        selected.iter().map(|data| Arc::new(FontFile {
            faces: Font::iter(Bytes::new(*data)).collect(),
            byte_len: data.len(),
        })).collect()
    })
}

/// The bundled faces and their book, parsed once per process.
pub fn bundled() -> &'static Arc<FontCollection> {
    static BUNDLED: OnceLock<Arc<FontCollection>> = OnceLock::new();
    BUNDLED.get_or_init(|| Arc::new(FontCollection::new(bundled_files())))
}

fn empty() -> &'static Arc<FontCollection> {
    static EMPTY: OnceLock<Arc<FontCollection>> = OnceLock::new();
    EMPTY.get_or_init(|| Arc::new(FontCollection::new([])))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn stix_math() -> &'static [u8] { include_bytes!("../fonts/STIXTwoMath-Regular.otf") }

    #[test]
    fn bundled_collection_is_parsed_once() {
        let a = bundled();
        let b = bundled();
        assert!(Arc::ptr_eq(a, b));
        assert_eq!(a.fonts.len(), 15);
        assert!(a.book.select_family("stix two math").next().is_some());
    }

    #[test]
    fn identical_supplied_bytes_share_parsed_faces() {
        let copy = stix_math().to_vec();
        let first = FontSet::new([copy.as_slice()]).unwrap();
        let second = FontSet::new([stix_math()]).unwrap();
        assert_eq!(first.digest(), second.digest());
        assert!(Arc::ptr_eq(&first.files[0], &second.files[0]));
        assert_eq!(first.face_count(), 1);
        assert_eq!(first.byte_len(), stix_math().len());
        // The combined collection is built once per set and lists the set first.
        let combined = first.collection(true);
        assert!(Arc::ptr_eq(&combined, &first.collection(true)));
        assert_eq!(combined.fonts.len(), 16);
        assert_eq!(first.collection(false).fonts.len(), 1);
        drop((first, second, combined));
    }

    #[test]
    fn rejects_unreadable_font_and_reports_index() {
        assert_eq!(FontSet::new([stix_math(), &[0u8, 1, 2][..]]).err(), Some(1));
        assert!(collection(&[&[0u8, 1, 2]], None, true).is_err());
    }

    #[test]
    fn registry_does_not_retain_released_fonts() {
        let data = include_bytes!("../fonts/DejaVuSansMono.ttf").to_vec();
        let digest = sha256::digest(&data);
        let set = FontSet::new([data.as_slice()]).unwrap();
        assert!(is_registered(&digest));
        drop(set);
        assert!(!is_registered(&digest));
    }
}
