# API-Review vor 2.0.0

Grundlage: der Quelltext von `main` nach 1.7.0 (64c5661), Module `SwiftTypst` (285 Zeilen mit
`public`) und `SwiftTypstUniverse` (79 Zeilen). Eine Baseline aus Symbol-Graphen gibt es noch nicht
(siehe H1). Verglichen wurde mit Swift-Math-Engine (`Docs/API/REVIEW-1.0.md`), Swift-GFM,
Swift-Liquid und Swift-JSON.

Swift-Typst folgt seit 1.0 Semantic Versioning. Jede Entfernung, Umbenennung oder neue Enum-Case
braucht also 2.0.0. Weil zwei Apps die API schon nutzen (TypstDocs und MarkDocs über
`ViewMarkdownPublishing`), schlage ich anders als bei Math-Engine vor 1.0 einen Zwischenschritt vor:
1.8.0 bringt die neuen Namen neben den alten, die alten werden `@available(*, deprecated, renamed:)`.
Beide Apps ziehen in 1.8 um, 2.0.0 entfernt dann nur noch.

**Status: entschieden am 20.12.2026.** Alle Empfehlungen werden so übernommen („alles wie
empfohlen"). Bei den drei Punkten ohne eindeutige Empfehlung gilt: A2 `hover` (einheitlich mit
Swift-Highlight, Swift-LSP und Math-Engine), D2 statische Einstellung, F1 stabil ab 2.0. B7 kam
bei der ersten API-Baseline dazu. H1 ist mit der Baseline, dem Beispiel-Check und den
Stabilitätsregeln im README umgesetzt. H2 (1.8.0, nur Swift) bringt A1–A4, B1, C1, C4 (ohne `Codable`), C6, D1,
G1, G3 und G8.

Zwei Abweichungen beim Umsetzen: G2 (`async`) geht nicht additiv, weil eine gleichnamige
`async`-Überladung jeden bestehenden Aufruf aus einem `async`-Kontext zu „expression is 'async' but
is not marked with 'await'" macht; es wandert nach 2.0. G4 (`TypstProject(directory:)`) entfällt
vorerst: TypstDocs' Ordnermodell (Hauptdatei-Wahl, Paketordner, Fonts) ist reicher als ein
Engine-Lader und gehört in Swift-DocStudio `ProjectFiles`. Die Punkte, die eine neue Bridge
brauchen (D2, E2, G5–G7), kommen mit dem nächsten Bridge-Release.

## A. Namen

| # | Befund | Vorschlag | Empfehlung |
|---|---|---|---|
| A1 | `jump(page:x:y:)` und `documentPositions(in:at:)` sind die zwei Richtungen derselben Funktion (Vorschau → Quelle, Quelle → Vorschau). „Document" ist mehrdeutig: Quelle oder Layout? | `documentPositions(in:at:)` → `previewPositions(in:at:)`. `jump(page:x:y:)` bleibt, Doku nennt die Richtung. | Übernehmen. |
| A2 | `tooltip(in:at:side:)` und `TypstTooltip` heißen wie in `typst-ide`. Swift-Highlight, Swift-LSP und Math-Engines LanguageService sagen „hover". | `hover(in:at:side:)`, `TypstHover`. | Übernehmen (entschieden; Upstream-Nähe wog weniger als Einheitlichkeit mit den eigenen Paketen). |
| A3 | `TypstFontSet(data:)` nimmt ein Array von Font-Dateien; das Label `data` sagt nicht, was drin ist. | `TypstFontSet(fonts:)`. | Übernehmen. |
| A4 | `TypstCompletions.from` ist der UTF-8-Beginn des zu ersetzenden Texts. `from` ist ohne Doku nicht verständlich. | Mit C1 zu `replacementRange: Range<Int>`. | Übernehmen. |
| A5 | `TypstPackageArchive.Error` überdeckt innerhalb des Namensraums `Swift.Error`. | Entfällt mit E1 (Archivfehler werden Codes von `TypstError`). | Übernehmen. |
| A6 | Die Schwester-Engines heißen `…Engine`, Swift-Typst hat `TypstCompiler`. `TypstEngine` ist aber schon in `SwiftMathTypst` vergeben. | `TypstCompiler` behalten. | So lassen. |

## B. Fläche verkleinern

| # | Befund | Vorschlag | Empfehlung |
|---|---|---|---|
| B1 | Zwei `compilePDF(_:options:)` und `TypstPDFResult` doppeln `compile(_:options:)`, dessen Ergebnis alles davon und dazu die Positionen hat. Nutzer: MarkDocs (8 Treffer), TypstDocs (5). | 1.8: `deprecated, renamed: "compile(_:options:)"`. 2.0: entfernen. | Übernehmen. |
| B2 | Zehn Ergebnis-Typen sind öffentlich `Decodable`, mehrere mit öffentlichem `init(from:)` (`TypstDiagnostic`, `TypstCompletions`, `TypstTooltip`, `TypstDefinition`, `TypstJump`, `TypstSemanticToken`, `TypstHeading`, `TypstLabel`, `TypstFix`, `TypstLabelPosition`). Damit ist das JSON der Bridge Teil der API: jede Schlüsseländerung im Rust-Code bricht Clients. | Dekodieren über interne DTOs. Wo Persistenz sinnvoll ist, `Codable` mit eigenem, dokumentiertem Format (C4). | Übernehmen. |
| B3 | `TypstDiagnostic` und `TypstDiagnostic.Note` haben `path`, `start`, `end` und zusätzlich das berechnete `range`. Zwei Wege zum selben Wert. | Nur `range: TypstSourceRange?`. | Übernehmen. |
| B4 | `TypstProject` hat `fonts: [Data]` und `fontSet: TypstFontSet?`, dazu zwei Initialisierer mit demselben Label `fonts:` und verschiedenen Typen. Rohe Fonts werden bei jedem Compile neu geparst; die Doku rät selbst zu `fontSet`. | Eine Eigenschaft `fonts: TypstFontSet?`; rohe Dateien über `TypstFontSet(fonts:)`. Ein Initialisierer. | Übernehmen. TypstDocs: eine Stelle. |
| B5 | `TypstPackage.name` ist ein `String`, `spec` ein berechnetes `try?`-Optional, `init(spec:files:)` eine Erweiterung. Ein falscher Name fällt erst beim Compile auf. | `spec: TypstPackageSpec` gespeichert, `name` und `init(name:files:)` entfallen. | Übernehmen. |
| B6 | `TypstResolution` hat öffentliche `var`s mit Defaults; Nutzer lesen das Ergebnis nur. | `let` und interner Initialisierer. `rounds` bleibt für Diagnose. | Übernehmen. |
| B7 | `TypstUniverse.vendoredPackage(_:in:limits:)` ist öffentlich, weil es in einer `public extension` steht; gemeint war es als Hilfe für `resolve`. | 2.0: intern. Bis dahin dokumentiert und in der Baseline. | Übernehmen. |

## C. Typen und Konsistenz

| # | Befund | Vorschlag | Empfehlung |
|---|---|---|---|
| C1 | Quellbereiche kommen in vier Formen: `TypstSourceRange` (Pfad, Start, Ende), lose `start`/`end` (`TypstSemanticToken`, `TypstHeading` mit vier Feldern, `TypstFix.Edit`), `TypstJump.source(path:offset:)` und `TypstCompletions.from`. | Bereiche in einer Datei als `Range<Int>` (`token.range`, `heading.range`, `heading.titleRange`, `completions.replacementRange`); mit Pfad als `TypstSourceRange` (`edit.range`). UTF-8 bleibt die Einheit, UTF-16 kommt über G1. | Übernehmen. |
| C2 | Enums, die mit Typst wachsen: `TypstCompletion.Kind` (neue Arten in `typst-ide`), `TypstPDFStandard` (neue Standards in `typst-pdf`), außerdem `TypstDefinition`, `TypstJump`, `TypstTooltip`, `TypstUniverseEvent`. Eine neue Case bricht jedes erschöpfende `switch`, ein Typst-Upgrade würde so zum Major. | `TypstCompletion.Kind` und `TypstPDFStandard` werden erweiterbare Structs wie `TypstFix.Kind`; `TypstPDFStandard.supported` ersetzt `allCases` für Picker. Die übrigen bleiben Enums; das README sagt, dass eine neue Case dort ein Major ist. | Übernehmen. |
| C3 | `TypstSemanticToken.tag` ist ein freier `String`; TypstDocs übersetzt ihn selbst in Token-Typen. | `TypstSemanticToken.Kind` als erweiterbarer Struct mit Konstanten für die Tags von `typst-ide`. | Übernehmen. |
| C4 | Konformitäten fehlen: `TypstDiagnostic` ist nicht `Hashable`, `TypstCompileResult` nur `Sendable`, `TypstFile` nicht `Codable`; `TypstSourceRange` und `TypstDiagnostic` haben keinen öffentlichen Initialisierer, Apps können sie in Tests nicht bauen. | `Hashable` und `Codable` (eigenes Format) für die Werttypen, öffentliche Initialisierer für `TypstSourceRange` und `TypstDiagnostic`. Kein `Identifiable`: es gibt keine natürliche ID. | Übernehmen (additiv bis auf B2). |
| C5 | Bei `compile(export: false)` ist `TypstCompileResult.pdf` leer statt abwesend. | `pdf: Data?`. | Übernehmen. |
| C6 | `TypstLabelPosition` wiederholt `page`, `x`, `y`, die `TypstDocumentPosition` schon hat. | `TypstLabelPosition.position: TypstDocumentPosition`. | Übernehmen. |
| C7 | Vor dem ersten Compile liefern `svg(page:)` und `mergedSVG` `nil`, `svgPages` und `labels()` ein leeres Array, `html` kompiliert selbst. | Verhalten beibehalten, in jeder Doku gleich formuliert. | So lassen. |
| C8 | `TypstTemplateProject.files` ist `[String: Data]`, überall sonst `[String: TypstFile]`. | `[String: TypstFile]`. | Übernehmen. |

## D. Optionen und Ausgaben

| # | Befund | Vorschlag | Empfehlung |
|---|---|---|---|
| D1 | `TypstSession.init` nimmt `TypstCompileOptions`, nutzt aber nur Inputs, Uhr und Grenzen. PDF-Einstellungen, Labels, Cache und Abbruch werden still ignoriert, und `compile(options:)` wirft, wenn `inputs` abweicht. | `inputs` wandert in `TypstProject` (es ist, wie die Dateien, Teil dessen, was das Dokument sieht). Der Session-Init nimmt nur noch `limits:`; die Uhr setzt `setClock`. Später möglich: `setInputs`. | Übernehmen. |
| D2 | `cacheRetention` ist eine Option pro Compile, wirkt aber auf den prozessweiten Cache aller Compiler und Sessions. | Statische Einstellung `TypstCompiler.cacheRetention` plus `TypstCompiler.evictCache(keeping:)`. | Übernehmen (entschieden). |
| D3 | PDF gibt es am Compiler und an der Session, SVG und HTML nur an der Session, PNG gar nicht. | Ein Ausgabetyp `TypstOutput` (erweiterbarer Struct mit `.pdf(_:)`, `.svg(pages:merged:gap:)`, `.html(pretty:)`), `compile(_:output:options:)` am Compiler und `export(_:)` an der Session. PNG kommt als weitere Ausgabe, sobald `typst-render` freigegeben ist (G9). | Übernehmen; die genaue Form klärt die Umsetzung. |

## E. Fehler

| # | Befund | Vorschlag | Empfehlung |
|---|---|---|---|
| E1 | Drei Fehlerformen: `TypstError` (Struct mit erweiterbarem `Code`, gut), `TypstPackageArchive.Error` (Struct mit geschlossenem Enum `Reason`) und `TypstUniverseError` (geschlossenes Enum mit `String`-Werten wie `network(String)`, `cache(String)`). Neue Cases brechen Clients, die Strings werden zu Formatversprechen. | Überall das Muster von `TypstError`: Struct, erweiterbarer `Code`, `message`, typisierte Kontextfelder (Paket, erwartete und tatsächliche Prüfsumme). Archivfehler werden Codes von `TypstError`, Universe-Fehler bekommen `TypstUniverseError.Code`. | Übernehmen. |
| E2 | Jede gescheiterte Session-Abfrage wird zu `.invalidRequest`, auch ein interner Fehler der Bridge. | Die Bridge liefert einen Code mit; Swift unterscheidet `invalidRequest`, `bridgeError` und neu `noDocument`. | Übernehmen. |

## F. SwiftTypstUniverse

| # | Befund | Vorschlag | Empfehlung |
|---|---|---|---|
| F1 | `Package.swift` nennt das Produkt „experimental in 1.4.0", README und CHANGELOG sagen nichts dazu. TypstDocs liefert es aus. | Ab 2.0 stabil. Bis dahin steht es schon in der Baseline, damit jede Änderung sichtbar ist. | Übernehmen (entschieden). |
| F2 | `latestVersion(of:)` und `versions(of:)` nehmen einen nackten Namen, der Namensraum `@preview` ist implizit. | So lassen, in der Doku nennen. | So lassen. |
| F3 | `resolve(_:)` kompiliert die Session bis zu 16-mal ohne Export. | So lassen, Kosten in der Doku nennen. | So lassen. |

## G. Ergänzungen ohne Bruch (1.8.0)

Diese Punkte brechen nichts und können vor 2.0 kommen. Wo TypstDocs heute selbst nachrüstet, steht die Datei dabei.

| # | Ergänzung | Heute in TypstDocs |
|---|---|---|
| G1 | UTF-16-, Zeilen- und `String.Index`-Umrechnung für alle Offsets, z. B. `TypstSourceMap(text:)`. | `SourceOffsets.swift` (108 Zeilen) |
| G2 | `async`-Varianten von `compile` und den Abfragen; Task-Abbruch setzt das Token. | `Task.detached` um jeden Aufruf |
| G3 | Sammel-Updates `apply(_: [TypstSession.Update])`, atomar wie in der Bridge schon heute. | Einzelaufrufe |
| G4 | `TypstProject(directory:)` mit Erkennung von Fonts und Paketordnern. | `TypstProjectFolder.swift` (174 Zeilen) |
| G5 | Font-Familien eines `TypstFontSet` und der gebündelten Fonts auflisten. | Liest fehlende Familien aus Diagnosetexten |
| G6 | Seitenmaße (Breite, Höhe je Seite) im Ergebnis. | parst PDF bzw. SVG |
| G7 | Versionsabfrage der Bridge (`swift_typst_bridge_version`) und Prüfung beim ersten Aufruf, Fehler `.bridgeMismatch`. | – |
| G8 | `internal import CTypstBridge`, damit die C-Funktionen garantiert nicht zur API gehören. | – |
| G9 | PNG über `typst-render` (neue Risikoentscheidung nötig), harte Zeitgrenze, Metriken je Phase. | – |

## H. Danach

- H1 Vorher, in einem Werkzeug-Release 1.7.x ohne neues Bridge-Asset: Public-API-Baseline für Linux und macOS in CI nach dem Muster von Math-Engines `Tools/API/api.py`, Kompilier-Check für die Swift-Beispiele in README und DocC, Stabilitätsregeln im README. So ist jeder Bruch danach in der Baseline sichtbar.
- H2 Die Entscheidungen setze ich in 1.8.0 additiv um: neue Namen und Typen neben den alten, alte als `deprecated, renamed:`. Dazu Tests, DocC, CHANGELOG. TypstDocs und MarkDocs ziehen in 1.8 um.
- H3 2.0.0 entfernt das Veraltete und bringt die Brüche, die sich nicht parallel anbieten lassen (B2, C2, C5, E1), mit Migrationsleitfaden im DocC und neuer Baseline.
- H4 Das JSON zwischen Swift und Rust bleibt intern und darf sich dann frei ändern (B2).
