import Foundation
import Testing
@testable import SwiftTypst

private let outer = try! TypstPackageSpec("@preview/outer:1.0.0")
private let inner = try! TypstPackageSpec("@preview/inner:0.2.0")

private func session(_ text: String) throws -> TypstSession {
    try TypstSession(TypstProject(main: "main.typ", files: ["main.typ": .text(text)]), options: .init(clock: .unavailable))
}

@Test func packageSpecsParseAndPrint() throws {
    let spec = try TypstPackageSpec("@preview/cetz:0.4.2")
    #expect(spec.namespace == "preview" && spec.name == "cetz")
    #expect(spec.version == TypstPackageVersion(major: 0, minor: 4, patch: 2))
    #expect(spec.description == "@preview/cetz:0.4.2")
    #expect(try TypstPackageSpec("@local/my-pkg_2:10.0.1").name == "my-pkg_2")
    for invalid in ["preview/cetz:0.4.2", "@preview/cetz", "@preview/cetz:0.4", "@preview/cetz:0.4.2.1",
                    "@preview/cetz:0.4.x", "@/cetz:1.0.0", "@preview/1cetz:1.0.0", "@pre view/cetz:1.0.0", "@preview/cetz:-1.0.0"] {
        #expect(throws: TypstError.self, "\(invalid)") { try TypstPackageSpec(invalid) }
    }
    #expect(try TypstPackageVersion("1.10.0") > TypstPackageVersion("1.9.9"))
    #expect([inner, outer, try TypstPackageSpec("@preview/inner:0.10.0")].sorted().map(\.description)
            == ["@preview/inner:0.2.0", "@preview/inner:0.10.0", "@preview/outer:1.0.0"])
    let json = try JSONEncoder().encode([spec])
    #expect(String(decoding: json, as: UTF8.self) == #"["@preview\/cetz:0.4.2"]"#)
    #expect(try JSONDecoder().decode([TypstPackageSpec].self, from: json) == [spec])
    #expect(TypstPackage(spec: spec, files: [:]).name == "@preview/cetz:0.4.2")
    #expect(TypstPackage(name: "nonsense", files: [:]).spec == nil)
}

@Test func archivesUnpackAndCheckTheirManifest() throws {
    let unpacked = try TypstPackageArchive.unpack(PackageFixtures.outer, expecting: outer)
    #expect(unpacked.package.name == "@preview/outer:1.0.0")
    #expect(unpacked.package.files.keys.sorted() == ["src/lib.typ", "typst.toml"])
    #expect(unpacked.manifest.name == "outer")
    #expect(unpacked.manifest.version == outer.version)
    #expect(unpacked.manifest.entrypoint == "src/lib.typ")
    #expect(unpacked.manifest.license == "MIT")
    #expect(unpacked.manifest.authors == ["Fixture"])
    #expect(unpacked.sha256.count == 64 && unpacked.sha256 == unpacked.sha256.lowercased())
    #expect(unpacked.template == nil && unpacked.manifest.categories.isEmpty)
    let thesis = try TypstPackageArchive.unpack(PackageFixtures.thesis, expecting: TypstPackageSpec("@preview/thesis:1.0.0"))
    #expect(thesis.template == .init(path: "template", entrypoint: "main.typ", thumbnail: "thumbnail.png"))
    #expect(thesis.manifest.categories == ["thesis"] && thesis.manifest.keywords == ["university"])

    func reason(_ data: Data, _ spec: TypstPackageSpec, limits: TypstPackageArchive.Limits = .default) -> TypstPackageArchive.Error.Reason? {
        let error = #expect(throws: TypstPackageArchive.Error.self) { try TypstPackageArchive.unpack(data, expecting: spec, limits: limits) }
        return error?.reason
    }
    #expect(reason(PackageFixtures.outer, inner) == .manifestMismatch)
    #expect(reason(PackageFixtures.symlink, try TypstPackageSpec("@preview/symlink:1.0.0")) == .invalidArchive)
    #expect(reason(PackageFixtures.future, try TypstPackageSpec("@preview/future:1.0.0")) == .incompatibleCompiler)
    #expect(reason(Data("not gzip".utf8), outer) == .invalidArchive)
    #expect(reason(Data(), outer) == .invalidArchive)
    #expect(reason(PackageFixtures.outer, outer, limits: .init(maximumFiles: 1, maximumBytes: 1 << 20, maximumRatio: 100)) == .tooLarge)
    #expect(reason(PackageFixtures.outer, outer, limits: .init(maximumFiles: -1, maximumBytes: 0, maximumRatio: 0)) == .invalidRequest)
}

@Test func sessionReportsAndAcceptsMissingPackages() throws {
    let session = try session("#import \"@preview/outer:1.0.0\": greet\n#greet")
    let first = #expect(throws: TypstError.self) { try session.compile(export: false) }
    #expect(first?.code == .compilationFailed)
    #expect(first?.missingPackages == [outer])

    // The supplied package imports the next one.
    try session.setPackage(TypstPackageArchive.unpack(PackageFixtures.outer, expecting: outer).package)
    let second = #expect(throws: TypstError.self) { try session.compile(export: false) }
    #expect(second?.missingPackages == [inner])

    try session.setPackage(TypstPackageArchive.unpack(PackageFixtures.inner, expecting: inner).package)
    let result = try session.compile()
    #expect(result.missingPackages.isEmpty)
    #expect(result.pdf.starts(with: Data("%PDF".utf8)))

    try session.removePackage(inner)
    #expect(throws: TypstError.self) { try session.removePackage(inner) }
    let third = #expect(throws: TypstError.self) { try session.compile(export: false) }
    #expect(third?.missingPackages == [inner])
}

@Test func projectsWithPackagesCompileInOneShot() throws {
    let packages = try [(outer, PackageFixtures.outer), (inner, PackageFixtures.inner)]
        .map { try TypstPackageArchive.unpack($0.1, expecting: $0.0).package }
    let project = TypstProject(main: "main.typ", files: ["main.typ": .text("#import \"@preview/outer:1.0.0\": greet\n#greet")], packages: packages)
    #expect(try TypstCompiler().compile(project).pdf.starts(with: Data("%PDF".utf8)))
    let missing = #expect(throws: TypstError.self) {
        try TypstCompiler().compile(TypstProject(main: "main.typ", files: ["main.typ": .text("#import \"@preview/outer:1.0.0\"")]))
    }
    #expect(missing?.missingPackages == [outer])
}

@Test func sessionRejectsInvalidPackages() throws {
    let session = try session("Hi")
    #expect(throws: TypstError.self) { try session.setPackage(TypstPackage(name: "nonsense", files: ["a.typ": .text("")])) }
    #expect(throws: TypstError.self) { try session.setPackage(TypstPackage(spec: outer, files: [:])) }
    #expect(throws: TypstError.self) { try session.setPackage(TypstPackage(spec: outer, files: ["../a.typ": .text("")])) }
    _ = try session.compile()
}

@Test func packageIndexFeedsImportCompletions() throws {
    let text = "#import \"@\""
    let session = try session(text)
    try session.setPackageIndex([
        .init(spec: try TypstPackageSpec("@preview/cetz:0.4.2"), description: "Drawing"),
        .init(spec: try TypstPackageSpec("@preview/cetz:0.3.0")),
    ])
    let completions = try #require(try session.completions(at: text.utf8.count - 1, explicit: true))
    let labels = completions.completions.map(\.label)
    #expect(labels.contains { $0.contains("@preview/cetz:0.4.2") }, "\(labels)")
    #expect(!labels.contains { $0.contains("0.3.0") }, "\(labels)")
}
