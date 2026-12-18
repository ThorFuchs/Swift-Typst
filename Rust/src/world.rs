use std::{collections::{BTreeMap, HashMap, HashSet}, ops::Range, str::FromStr, sync::{Arc, Mutex}};
use ecow::EcoString;
use typst::{
    Feature, Library, LibraryExt, World,
    diag::{FileError, FileResult, PackageError},
    foundations::{Bytes, Datetime, Dict, Duration, IntoValue, NativeElement, Recipe, Selector, Styles, Transformation},
    syntax::{FileId, RootedPath, Source, Span, VirtualPath, VirtualRoot, package::PackageSpec},
    text::{Font, FontBook, FontFamily, FontList, TextElem},
    math::EquationElem,
    utils::LazyHash,
};
use crate::{Request, fonts::{self, FontCollection, FontSet}};

#[derive(Clone)]
pub struct MemoryWorld {
    library: Arc<LazyHash<Library>>,
    /// What the library was built from, to build its HTML variant.
    inputs: Arc<BTreeMap<String, String>>,
    bundled_fonts: bool,
    main: FileId,
    files: HashMap<FileId, Bytes>,
    sources: HashMap<FileId, Source>,
    fonts: Arc<FontCollection>,
    clock: Option<i64>,
    local_offset: i32,
    /// Packages with at least one supplied file.
    packages: HashSet<PackageSpec>,
    /// Package index shown by package completions.
    index: Arc<Vec<(PackageSpec, Option<EcoString>)>>,
    /// Packages the last compile asked for but that weren't supplied. Each
    /// compile gets a fresh probe (`with_fresh_probe`); comemo replays the
    /// tracked file calls when it validates a cache hit, so cached results
    /// still report their missing packages.
    missing: Arc<Mutex<HashSet<PackageSpec>>>,
}

/// One file of a package given to `MemoryWorld::set_package`.
pub struct PackageFile<'a> { pub path: &'a str, pub data: &'a [u8] }

fn path(input: &str) -> Result<VirtualPath, String> {
    if input.is_empty() || input.starts_with('/') || input.contains('\\') || input.contains('\0')
        || input.split('/').any(|part| part.is_empty() || part == "." || part == "..") {
        return Err(format!("invalid virtual path: {input:?}"));
    }
    VirtualPath::new(input).map_err(|e| format!("invalid virtual path {input:?}: {e}"))
}

/// Checks a relative virtual path without building it.
pub fn validate_path(input: &str) -> Result<(), String> { path(input).map(|_| ()) }

fn buffer(blob: &[u8], offset: usize, length: usize) -> Result<&[u8], String> {
    let end = offset.checked_add(length).ok_or("buffer range overflow")?;
    blob.get(offset..end).ok_or_else(|| "buffer range is outside request data".to_string())
}

impl MemoryWorld {
    pub fn new(request: &Request, blob: &[u8], font_set: Option<&FontSet>) -> Result<Self, String> {
        let main = FileId::new(RootedPath::new(VirtualRoot::Project, path(&request.main)?));
        let mut files = HashMap::new();
        let mut sources = HashMap::new();
        let mut packages = HashSet::new();
        for file in &request.files {
            let root = match &file.package {
                Some(spec) => {
                    let spec = PackageSpec::from_str(spec).map_err(|e| e.to_string())?;
                    packages.insert(spec.clone());
                    VirtualRoot::Package(spec)
                }
                None => VirtualRoot::Project,
            };
            let id = FileId::new(RootedPath::new(root, path(&file.path)?));
            let data = buffer(blob, file.offset, file.length)?;
            if files.contains_key(&id) { return Err(format!("duplicate virtual path: {}", file.path)); }
            if let Ok(text) = std::str::from_utf8(data) {
                sources.insert(id, Source::new(id, text.to_owned()));
            }
            files.insert(id, Bytes::new(data.to_vec()));
        }
        if !files.contains_key(&main) { return Err(format!("main source not found: {}", request.main)); }
        if !sources.contains_key(&main) { return Err("main source is not valid UTF-8".into()); }
        let inline: Vec<&[u8]> = request.fonts.iter()
            .map(|range| buffer(blob, range.offset, range.length))
            .collect::<Result<_, _>>()?;
        let fonts = fonts::collection(&inline, font_set, request.bundled_fonts)?;
        if request.clock_unix_seconds.is_some_and(|seconds| time::OffsetDateTime::from_unix_timestamp(seconds).is_err()) {
            return Err("invalid clock timestamp".into());
        }
        if request.local_offset_seconds.unsigned_abs() >= 86_400 { return Err("local UTC offset must be less than 24 hours".into()); }
        let library = library(&request.inputs, request.bundled_fonts, false);
        Ok(Self {
            library,
            inputs: Arc::new(request.inputs.clone()),
            bundled_fonts: request.bundled_fonts,
            main, files, sources, fonts,
            clock: request.clock_unix_seconds,
            local_offset: request.local_offset_seconds,
            packages,
            index: Arc::new(Vec::new()),
            missing: Arc::default(),
        })
    }
}

impl MemoryWorld {
    /// The identifier of a project file.
    pub fn project_file(&self, relative: &str) -> Result<FileId, String> {
        Ok(FileId::new(RootedPath::new(VirtualRoot::Project, path(relative)?)))
    }

    /// The current source of a project file.
    pub fn project_source(&self, relative: &str) -> Result<Source, String> {
        let id = self.project_file(relative)?;
        self.sources.get(&id).cloned().ok_or_else(|| format!("source not found: {relative}"))
    }

    /// Replaces or adds the text of a project file. An existing source is
    /// updated incrementally, so only the changed part is parsed again and
    /// the next compile reuses everything else. Returns the changed byte range.
    pub fn set_source(&mut self, relative: &str, text: &str) -> Result<Range<usize>, String> {
        let id = self.project_file(relative)?;
        let range = match self.sources.get_mut(&id) {
            Some(source) => source.replace(text),
            None => {
                self.sources.insert(id, Source::new(id, text.to_owned()));
                0..text.len()
            }
        };
        self.files.insert(id, Bytes::new(text.as_bytes().to_vec()));
        Ok(range)
    }

    /// Replaces or adds a binary project file, such as an image.
    pub fn set_file(&mut self, relative: &str, data: &[u8]) -> Result<(), String> {
        let id = self.project_file(relative)?;
        self.sources.remove(&id);
        if let Ok(text) = std::str::from_utf8(data) {
            self.sources.insert(id, Source::new(id, text.to_owned()));
        }
        self.files.insert(id, Bytes::new(data.to_vec()));
        Ok(())
    }

    /// Removes a project file; the main file can't be removed.
    pub fn remove_file(&mut self, relative: &str) -> Result<(), String> {
        let id = self.project_file(relative)?;
        if id == self.main { return Err("the main source can't be removed".into()); }
        self.sources.remove(&id);
        self.files.remove(&id);
        Ok(())
    }

    /// Replaces all files of a package, or adds the package.
    pub fn set_package(&mut self, spec: &str, files: &[PackageFile<'_>]) -> Result<(), String> {
        let spec = PackageSpec::from_str(spec).map_err(|e| e.to_string())?;
        if files.is_empty() { return Err(format!("package {spec} has no files")); }
        self.drop_package(&spec);
        let root = VirtualRoot::Package(spec.clone());
        for file in files {
            let id = FileId::new(RootedPath::new(root.clone(), path(file.path)?));
            if self.files.contains_key(&id) { return Err(format!("duplicate virtual path: {spec}/{}", file.path)); }
            if let Ok(text) = std::str::from_utf8(file.data) {
                self.sources.insert(id, Source::new(id, text.to_owned()));
            }
            self.files.insert(id, Bytes::new(file.data.to_vec()));
        }
        self.packages.insert(spec);
        Ok(())
    }

    /// Removes all files of a package. Removing an absent package is an error.
    pub fn remove_package(&mut self, spec: &str) -> Result<(), String> {
        let spec = PackageSpec::from_str(spec).map_err(|e| e.to_string())?;
        if !self.packages.contains(&spec) { return Err(format!("package not loaded: {spec}")); }
        self.drop_package(&spec);
        Ok(())
    }

    fn drop_package(&mut self, spec: &PackageSpec) {
        let inside = |id: &FileId| matches!(id.get().root(), VirtualRoot::Package(p) if p == spec);
        self.files.retain(|id, _| !inside(id));
        self.sources.retain(|id, _| !inside(id));
        self.packages.remove(spec);
    }

    /// Sets the package list offered by package completions.
    pub fn set_package_index(&mut self, entries: &[(String, Option<String>)]) -> Result<(), String> {
        let mut index = Vec::with_capacity(entries.len());
        for (spec, description) in entries {
            let spec = PackageSpec::from_str(spec).map_err(|e| format!("invalid package {spec:?}: {e}"))?;
            index.push((spec, description.as_deref().map(EcoString::from)));
        }
        self.index = Arc::new(index);
        Ok(())
    }

    /// A copy that records missing packages in a probe of its own.
    pub fn with_fresh_probe(&self) -> Self {
        Self { missing: Arc::default(), ..self.clone() }
    }

    /// Packages requested but not supplied since the probe was created,
    /// in canonical `@namespace/name:version` form, sorted.
    pub fn missing_packages(&self) -> Vec<String> {
        let missing = self.missing.lock().unwrap_or_else(|e| e.into_inner());
        let mut list: Vec<String> = missing.iter().map(ToString::to_string).collect();
        list.sort();
        list
    }

    /// The error for a file that isn't supplied. Files of packages that
    /// weren't supplied at all report the package, so callers can fetch it.
    fn not_found(&self, id: FileId) -> FileError {
        if let VirtualRoot::Package(spec) = id.get().root() && !self.packages.contains(spec) {
            self.missing.lock().unwrap_or_else(|e| e.into_inner()).insert(spec.clone());
            return FileError::Package(PackageError::NotFound(spec.clone()));
        }
        FileError::NotFound(id.vpath().get_without_slash().into())
    }

    /// Updates the clock exposed to `datetime.today()`.
    pub fn set_clock(&mut self, unix_seconds: Option<i64>, local_offset_seconds: i32) -> Result<(), String> {
        if unix_seconds.is_some_and(|seconds| time::OffsetDateTime::from_unix_timestamp(seconds).is_err()) {
            return Err("invalid clock timestamp".into());
        }
        if local_offset_seconds.unsigned_abs() >= 86_400 { return Err("local UTC offset must be less than 24 hours".into()); }
        self.clock = unix_seconds;
        self.local_offset = local_offset_seconds;
        Ok(())
    }
}

impl typst_ide::IdeWorld for MemoryWorld {
    fn upcast(&self) -> &dyn World { self }

    fn files(&self) -> Vec<FileId> {
        let mut files: Vec<FileId> = self.files.keys().copied().collect();
        files.sort_by_key(|id| display_id(*id));
        files
    }

    fn packages(&self) -> &[(PackageSpec, Option<EcoString>)] { &self.index }
}

impl MemoryWorld {
    /// The same world with Typst's experimental HTML feature enabled, as
    /// `typst compile --features html` does. Only HTML export uses it, so
    /// paged compiles never see the `html` module.
    pub fn for_html(&self) -> Self {
        let mut world = self.clone();
        world.library = library(&self.inputs, self.bundled_fonts, true);
        world
    }
}

/// Returns the standard library for the inputs. The most recently built
/// library per bundled-font mode and target is reused, so consecutive
/// compiles with the same inputs share one library and its precomputed hash.
fn library(inputs: &BTreeMap<String, String>, bundled_fonts: bool, html: bool) -> Arc<LazyHash<Library>> {
    type Entry = Option<(BTreeMap<String, String>, Arc<LazyHash<Library>>)>;
    static LAST: Mutex<[Entry; 4]> = Mutex::new([None, None, None, None]);
    let slot = usize::from(bundled_fonts) + 2 * usize::from(html);
    if let Some((key, library)) = &LAST.lock().unwrap_or_else(|e| e.into_inner())[slot] {
        if key == inputs { return library.clone(); }
    }
    let mut dict = Dict::new();
    for (key, value) in inputs { dict.insert(key.as_str().into(), value.clone().into_value()); }
    let mut builder = Library::builder().with_inputs(dict);
    if html { builder = builder.with_features([Feature::Html].into_iter().collect()); }
    let mut library = builder.build();
    if bundled_fonts {
        // A library-level show-set rule preserves source ranges and allows
        // the caller's document-level show rules to override this default.
        let mut math = Styles::new();
        math.set(TextElem::font, FontList(vec![FontFamily::new("STIX Two Math")]));
        library.styles.push(Recipe::new(
            Some(Selector::Elem(EquationElem::ELEM, None)),
            Transformation::Style(math),
            Span::detached(),
        ));
    }
    let library = Arc::new(LazyHash::new(library));
    LAST.lock().unwrap_or_else(|e| e.into_inner())[slot] = Some((inputs.clone(), library.clone()));
    library
}

pub fn display_id(id: FileId) -> String {
    let name = id.vpath().get_without_slash();
    match id.get().root() {
        VirtualRoot::Project => name.to_string(),
        VirtualRoot::Package(spec) => format!("{spec}/{name}"),
    }
}

impl World for MemoryWorld {
    fn library(&self) -> &LazyHash<Library> { &self.library }
    fn book(&self) -> &LazyHash<FontBook> { &self.fonts.book }
    fn main(&self) -> FileId { self.main }
    fn source(&self, id: FileId) -> FileResult<Source> {
        if let Some(source) = self.sources.get(&id) { return Ok(source.clone()); }
        if self.files.contains_key(&id) { return Err(FileError::InvalidUtf8); }
        Err(self.not_found(id))
    }
    fn file(&self, id: FileId) -> FileResult<Bytes> {
        self.files.get(&id).cloned().ok_or_else(|| self.not_found(id))
    }
    fn font(&self, index: usize) -> Option<Font> { self.fonts.fonts.get(index).cloned() }
    fn today(&self, offset: Option<Duration>) -> Option<Datetime> {
        let instant = time::OffsetDateTime::from_unix_timestamp(self.clock?).ok()?;
        let seconds = match offset {
            None => i64::from(self.local_offset),
            Some(duration) => {
                let [weeks, days, hours, minutes, seconds] = duration.decompose();
                weeks.checked_mul(604_800)?.checked_add(days.checked_mul(86_400)?)?
                    .checked_add(hours.checked_mul(3_600)?)?.checked_add(minutes.checked_mul(60)?)?
                    .checked_add(seconds)?
            }
        };
        let date = instant.checked_add(time::Duration::seconds(seconds))?.date();
        Datetime::from_ymd(date.year(), date.month() as u8, date.day())
    }
}
