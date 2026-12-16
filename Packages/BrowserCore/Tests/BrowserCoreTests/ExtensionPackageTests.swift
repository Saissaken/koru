import Foundation
import Testing
@testable import BrowserCore

/// Packages made with Python's zipfile, zlib and hashlib, so the reader is checked against other tools.
private enum Fixture {
    /// stored.txt (stored), deflated.txt (6921 bytes, level 9, dynamic Huffman), empty.txt and folder/.
    static let basic = Data(base64Encoded: """
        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
        """, options: .ignoreUnknownCharacters)!
    static let folder = Data(base64Encoded: """
        UEsDBBQAAAAIAEUwkF0hKs8oKwAAADQAAAARAAAAZXh0L21hbmlmZXN0Lmpzb26rVspLzE1VslIKSS0uUdJRKkstKs7MzwMKGOoZAPm5iXmZaUCpeLiEcS0A
        UEsDBBQAAAAIAEUwkF08LqYNKgAAACgAAAAPAAAAZXh0L2ljb25zL2EucG5nY2BkYmZhZWPn4OTi5uHl4xcQFBIWERUTl5CUkpaRlZNXUFRSVlFVUwcAUEsB
        AhQDFAAAAAgARTCQXSEqzygrAAAANAAAABEAAAAAAAAAAAAAAIABAAAAAGV4dC9tYW5pZmVzdC5qc29uUEsBAhQDFAAAAAgARTCQXTwupg0qAAAAKAAAAA8A
        AAAAAAAAAAAAAIABWgAAAGV4dC9pY29ucy9hLnBuZ1BLBQYAAAAAAgACAHwAAACxAAAAAAA=
        """, options: .ignoreUnknownCharacters)!
    static let dotDot = Data(base64Encoded: "UEsDBBQAAAAAAAAAIQCDFtyMAQAAAAEAAAAHAAAALi4vZXZpbHhQSwECFAMUAAAAAAAAACEAgxbcjAEAAAABAAAABwAAAAAAAAAAAAAAgAEAAAAALi4vZXZpbFBLBQYAAAAAAQABADUAAAAmAAAAAAA=")!
    static let abs = Data(base64Encoded: "UEsDBBQAAAAAAAAAIQCDFtyMAQAAAAEAAAAEAAAAL2Fic3hQSwECFAMUAAAAAAAAACEAgxbcjAEAAAABAAAABAAAAAAAAAAAAAAAgAEAAAAAL2Fic1BLBQYAAAAAAQABADIAAAAjAAAAAAA=")!
    static let backslash = Data(base64Encoded: "UEsDBBQAAAAAAAAAIQCDFtyMAQAAAAEAAAAHAAAAYVxiLnR4dHhQSwECFAMUAAAAAAAAACEAgxbcjAEAAAABAAAABwAAAAAAAAAAAAAAgAEAAAAAYVxiLnR4dFBLBQYAAAAAAQABADUAAAAmAAAAAAA=")!
    static let symlink = Data(base64Encoded: "UEsDBBQAAAAAAAAAIQAKuR8pCwAAAAsAAAAEAAAAbGluay9ldGMvcGFzc3dkUEsBAhQDFAAAAAAAAAAhAAq5HykLAAAACwAAAAQAAAAAAAAAAAAAAP+hAAAAAGxpbmtQSwUGAAAAAAEAAQAyAAAALQAAAAAA")!
    static let dupes = Data(base64Encoded: "UEsDBBQAAAAAAEUwkF1DvrfoAQAAAAEAAAAKAAAAUmVhZG1lLnR4dGFQSwMEFAAAAAAARTCQXfnvvnEBAAAAAQAAAAoAAABSRUFETUUudHh0YlBLAQIUAxQAAAAAAEUwkF1DvrfoAQAAAAEAAAAKAAAAAAAAAAAAAACAAQAAAABSZWFkbWUudHh0UEsBAhQDFAAAAAAARTCQXfnvvnEBAAAAAQAAAAoAAAAAAAAAAAAAAIABKQAAAFJFQURNRS50eHRQSwUGAAAAAAIAAgBwAAAAUgAAAAAA")!
    static let encrypted = Data(base64Encoded: "UEsDBBQAAQAAAAAAIQCsKpPYAgAAAAIAAAAKAAAAc2VjcmV0LnR4dGhpUEsBAhQDFAABAAAAAAAhAKwqk9gCAAAAAgAAAAoAAAAAAAAAAAAAAIABAAAAAHNlY3JldC50eHRQSwUGAAAAAAEAAQA4AAAAKgAAAAAA")!
    static let corruptedStored = Data(base64Encoded: "UEsDBBQAAAAAAAAAIQCFEUoNCwAAAAsAAAAFAAAAYS50eHRIZWxsbyB3b3JsZFBLAQIUAxQAAAAAAAAAIQCFEUoNCwAAAAsAAAAFAAAAAAAAAAAAAACAAQAAAABhLnR4dFBLBQYAAAAAAQABADMAAAAuAAAAAAA=")!
    static let fixed = Data(base64Encoded: "UEsDBBQAAAAIAAAAAACAiPnlCgAAABEAAAAJAAAAaGVsbG8udHh0y0jNyclXyECQAFBLAQIUABQAAAAIAAAAAACAiPnlCgAAABEAAAAJAAAAAAAAAAAAAAAAAAAAAABoZWxsby50eHRQSwUGAAAAAAEAAQA3AAAAMQAAAAAA")!
    static let storedBlock = Data(base64Encoded: "UEsDBBQAAAAIAAAAAADfZaClFgAAABEAAAAFAAAAcy50eHQBEQDu/3N0b3JlZCBibG9jayBkYXRhUEsBAhQAFAAAAAgAAAAAAN9loKUWAAAAEQAAAAUAAAAAAAAAAAAAAAAAAAAAAHMudHh0UEsFBgAAAAABAAEAMwAAADkAAAAAAA==")!
    static let crx = Data(base64Encoded: """
        Q3IyNAMAAAB8AAAAEmQKQHlCvfIhBvCEd2Lw88tNdk3HByBRFZoPifLG2srjRLsxEkX9b4TfmtfFs9B2rA6PU6c1bIiRPyD29y2wItJNCpYSINrUPBYXwamO
        eBKeAyc3EGXQlYZPFa2guEbBwOvFNIrcgvEEEgoQwohLIhhZGtMAdSgX3wloT1BLAwQUAAAACABFMJBdISrPKCsAAAA0AAAAEQAAAGV4dC9tYW5pZmVzdC5q
        c29uq1bKS8xNVbJSCkktLlHSUSpLLSrOzM8DChjqGQD5uYl5mWlAqXi4hHEtAFBLAwQUAAAACABFMJBdPC6mDSoAAAAoAAAADwAAAGV4dC9pY29ucy9hLnBu
        Z2NgZGJmYWVj5+Dk4ubh5eMXEBQSFhEVE5eQlJKWkZWTV1BUUlZRVVMHAFBLAQIUAxQAAAAIAEUwkF0hKs8oKwAAADQAAAARAAAAAAAAAAAAAACAAQAAAABl
        eHQvbWFuaWZlc3QuanNvblBLAQIUAxQAAAAIAEUwkF08LqYNKgAAACgAAAAPAAAAAAAAAAAAAACAAVoAAABleHQvaWNvbnMvYS5wbmdQSwUGAAAAAAIAAgB8
        AAAAsQAAAAAA
        """, options: .ignoreUnknownCharacters)!
    static let crxKey = Data(base64Encoded: "eUK98iEG8IR3YvDzy012TccHIFEVmg+J8sbayuNEuzESRf1vhN+a18Wz0HasDo9TpzVsiJE/IPb3LbAi0k0Klg==")!
    static let crxSignature = Data(base64Encoded: "2tQ8FhfBqY54Ep4DJzcQZdCVhk8VraC4RsHA68U0itw=")!
    static let crx2 = Data(base64Encoded: "Q3IyNAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA==")!
    /// The SHA-256 of deflated.txt in `basic`, and where its compressed bytes start.
    static let deflatedSHA256 = "2fec244dbe7f41c0ee10c7af22ec24544fb6da9ee181f98c0898009edbee50ae"
    static let deflatedStart = 94
    static let deflatedCompressedSize = 1870
    /// The id Chrome gives crxKey.
    static let crxID = "mciielccbifjbkndaahfcibhnpajgiep"
}

private func hex(_ bytes: [UInt8]) -> String {
    bytes.map { String(format: "%02x", $0) }.joined()
}

/// The error opening the archive throws, or nil when it opens.
private func openingError(_ data: Data) -> ExtensionPackageError? {
    do {
        _ = try ZipArchive(data)
        return nil
    } catch let error as ExtensionPackageError {
        return error
    } catch {
        Issue.record("unexpected error \(error)")
        return nil
    }
}

/// The error reading a file throws, or nil when it reads.
private func readingError(_ archive: ZipArchive, _ entry: ZipArchive.Entry) -> ExtensionPackageError? {
    do {
        _ = try archive.contents(of: entry)
        return nil
    } catch let error as ExtensionPackageError {
        return error
    } catch {
        Issue.record("unexpected error \(error)")
        return nil
    }
}

private func isMalformedOrChecksum(_ error: ExtensionPackageError?) -> Bool {
    guard let error else { return false }
    switch error {
    case .malformed, .checksumMismatch: return true
    default: return false
    }
}

private func isUnsupported(_ error: ExtensionPackageError?) -> Bool {
    guard let error else { return false }
    if case .unsupported = error { return true }
    return false
}

private func isMalformed(_ error: ExtensionPackageError?) -> Bool {
    guard let error else { return false }
    if case .malformed = error { return true }
    return false
}

/// The same bytes every run.
private func pseudoRandomBytes(count: Int, seed: UInt32) -> [UInt8] {
    var state = seed
    var bytes: [UInt8] = []
    for _ in 0..<count {
        state = state &* 1_664_525 &+ 1_013_904_223
        bytes.append(UInt8(truncatingIfNeeded: state >> 24))
    }
    return bytes
}

@Suite struct SHA256DigestTests {
    @Test func knownVectors() {
        #expect(hex(SHA256Digest.hash([UInt8]())) == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
        #expect(hex(SHA256Digest.hash(Array("abc".utf8))) == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        let twoBlocks = Array("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq".utf8)
        #expect(hex(SHA256Digest.hash(twoBlocks)) == "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1")
    }

    @Test func multipleBlocks() {
        var bytes: [UInt8] = []
        for i in 0..<200 {
            bytes.append(UInt8((i * 7 + 3) % 256))
        }
        let digest = SHA256Digest.hash(bytes)
        #expect(digest.count == 32)
        #expect(hex(digest) == "2c7e18c942ef065b526a2d4e5546283749cd3ddfb51d8fc71f42717363685f46")
        #expect(SHA256Digest.hash(Data(bytes)) == digest)
    }
}

@Suite struct ExtensionIDTests {
    @Test func hexDigitsBecomeLetters() {
        let half: [UInt8] = [0x01, 0x23, 0x45, 0x67, 0x89, 0xab, 0xcd, 0xef]
        let hash = half + half + [UInt8](repeating: 0xff, count: 16)
        #expect(ExtensionID.from(hash: hash) == "abcdefghijklmnopabcdefghijklmnop")
    }

    @Test func validity() {
        #expect(ExtensionID.isValid("abcdefghijklmnopabcdefghijklmnop"))
        #expect(ExtensionID.isValid(Fixture.crxID))
        #expect(!ExtensionID.isValid(""))
        #expect(!ExtensionID.isValid("abcdefghijklmnopabcdefghijklmno"))
        #expect(!ExtensionID.isValid("abcdefghijklmnopabcdefghijklmnopa"))
        #expect(!ExtensionID.isValid("qbcdefghijklmnopabcdefghijklmnop"))
        #expect(!ExtensionID.isValid("Abcdefghijklmnopabcdefghijklmnop"))
        #expect(!ExtensionID.isValid("ébcdefghijklmnopabcdefghijklmnop"))
    }

    @Test func randomIDsAreValidAndDiffer() {
        let first = ExtensionID.random()
        let second = ExtensionID.random()
        #expect(ExtensionID.isValid(first))
        #expect(ExtensionID.isValid(second))
        #expect(first != second)
    }

    @Test func publicKeyIDMatchesChrome() {
        #expect(ExtensionID.from(publicKey: Fixture.crxKey) == Fixture.crxID)
        #expect(hex(SHA256Digest.hash(Fixture.crxKey)) == "c2884b2218591ad300752817df09684f8cc149eb72ab0a33a60ee73da9c6f7f0")
    }
}

@Suite struct ZipArchiveTests {
    @Test func readsStoredDeflatedEmptyAndFolderEntries() throws {
        let archive = try ZipArchive(Fixture.basic)
        #expect(archive.entries.map(\.path) == ["stored.txt", "deflated.txt", "empty.txt", "folder"])
        #expect(archive.entries.map(\.isDirectory) == [false, false, false, true])
        #expect(archive.entries.map(\.size) == [12, 6921, 0, 0])
        #expect(archive.commonRoot == nil)

        let stored = try archive.contents(of: archive.entries[0])
        #expect(String(decoding: stored, as: UTF8.self) == "stored text\n")
        let deflated = try archive.contents(of: archive.entries[1])
        #expect(deflated.count == 6921)
        #expect(hex(SHA256Digest.hash(deflated)) == Fixture.deflatedSHA256)
        let empty = try archive.contents(of: archive.entries[2])
        let folder = try archive.contents(of: archive.entries[3])
        #expect(empty.isEmpty)
        #expect(folder.isEmpty)
    }

    @Test func fixedHuffmanAndStoredDeflateBlocks() throws {
        let fixed = try ZipArchive(Fixture.fixed)
        let hello = try #require(fixed.entries.first)
        let helloText = try fixed.contents(of: hello)
        #expect(String(decoding: helloText, as: UTF8.self) == "hello hello hello")

        let stored = try ZipArchive(Fixture.storedBlock)
        let entry = try #require(stored.entries.first)
        let storedText = try stored.contents(of: entry)
        #expect(String(decoding: storedText, as: UTF8.self) == "stored block data")
    }

    @Test func folderZipHasACommonRootAndExtracts() throws {
        let archive = try ZipArchive(Fixture.folder)
        #expect(archive.commonRoot == "ext")

        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("koru-extension-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try archive.extract(to: directory, droppingPrefix: "ext")

        let manifest = try Data(contentsOf: directory.appendingPathComponent("manifest.json"))
        #expect(String(decoding: manifest, as: UTF8.self) == #"{"name":"Test","version":"1.0","manifest_version":3}"#)
        let icon = try Data(contentsOf: directory.appendingPathComponent("icons").appendingPathComponent("a.png"))
        #expect([UInt8](icon) == (0..<40).map { UInt8($0) })
        #expect(!FileManager.default.fileExists(atPath: directory.appendingPathComponent("ext").path))

        // The folder must be new.
        #expect(throws: (any Error).self) { try archive.extract(to: directory) }
    }

    @Test func extractsWithoutAPrefix() throws {
        let archive = try ZipArchive(Fixture.folder)
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("koru-extension-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try archive.extract(to: directory)
        let manifestPath = directory.appendingPathComponent("ext").appendingPathComponent("manifest.json").path
        #expect(FileManager.default.fileExists(atPath: manifestPath))
    }

    @Test func rejectsUnsafeNames() {
        #expect(openingError(Fixture.dotDot) == .unsafePath("../evil"))
        #expect(openingError(Fixture.abs) == .unsafePath("/abs"))
        #expect(openingError(Fixture.backslash) == .unsafePath("a\\b.txt"))
    }

    @Test func rejectsLinksDuplicatesAndEncryption() {
        #expect(isUnsupported(openingError(Fixture.symlink)))
        #expect(isMalformed(openingError(Fixture.dupes)))
        #expect(openingError(Fixture.encrypted) == .unsupported("encrypted files"))
    }

    @Test func rejectsCorruptedData() throws {
        let stored = try ZipArchive(Fixture.corruptedStored)
        let entry = try #require(stored.entries.first)
        #expect(readingError(stored, entry) == .checksumMismatch("a.txt"))

        var bytes = [UInt8](Fixture.basic)
        bytes[Fixture.deflatedStart + Fixture.deflatedCompressedSize / 2] ^= 0x55
        let damaged = try ZipArchive(Data(bytes))
        #expect(isMalformedOrChecksum(readingError(damaged, damaged.entries[1])))
        // The other files still read.
        #expect(readingError(damaged, damaged.entries[0]) == nil)
    }

    @Test func rejectsTruncatedAndRandomData() {
        let truncated = Fixture.basic.prefix(Fixture.basic.count / 2)
        #expect(openingError(Data(truncated)) != nil)
        #expect(openingError(Data(Fixture.basic.prefix(10))) == .notAPackage)

        let random = openingError(Data(pseudoRandomBytes(count: 300, seed: 42)))
        #expect(random == .notAPackage || isMalformed(random))
    }

    @Test func inflaterRejectsBadInputWithoutCrashing() {
        // Block type 3 doesn't exist.
        #expect(throws: ExtensionPackageError.self) { try Inflater.inflate([0x07], from: 0, to: 1, limit: 100) }
        // Nothing at all.
        #expect(throws: ExtensionPackageError.self) { try Inflater.inflate([], from: 0, to: 0, limit: 100) }
        // More output than allowed.
        let bytes = [UInt8](Fixture.basic)
        let start = Fixture.deflatedStart
        let end = start + Fixture.deflatedCompressedSize
        #expect(throws: ExtensionPackageError.self) { try Inflater.inflate(bytes, from: start, to: end, limit: 100) }
        #expect(throws: ExtensionPackageError.self) { try Inflater.inflate(bytes, from: start, to: end - 10, limit: 6921) }
        #expect((try? Inflater.inflate(bytes, from: start, to: end, limit: 6921))?.count == 6921)
        // Random input either throws or stops; it never traps.
        for seed in 0..<500 {
            let garbage = pseudoRandomBytes(count: 1 + seed % 64, seed: UInt32(seed))
            _ = try? Inflater.inflate(garbage, from: 0, to: garbage.count, limit: 1 << 16)
        }
    }

    @Test func crc32() {
        #expect(CRC32.checksum(Array("123456789".utf8)) == 0xCBF4_3926)
        #expect(CRC32.checksum([]) == 0)
    }
}

@Suite struct CRXPackageTests {
    @Test func recognizesPackages() {
        #expect(CRXPackage.isCRX(Fixture.crx))
        #expect(CRXPackage.isCRX(Fixture.crx2))
        #expect(!CRXPackage.isCRX(Fixture.folder))
        #expect(!CRXPackage.isCRX(Data()))
    }

    @Test func readsAVersion3Package() throws {
        let package = try CRXPackage(Fixture.crx)
        #expect(package.id == Fixture.crxID)
        #expect(package.id == ExtensionID.from(publicKey: Fixture.crxKey))
        #expect(package.proofs.count == 1)
        let proof = try #require(package.proofs.first)
        #expect(proof.algorithm == .rsaSHA256)
        #expect(proof.publicKey == Fixture.crxKey)
        #expect(proof.signature == Fixture.crxSignature)
        #expect(proof.isDeveloperKey)
        #expect(!proof.isWebStoreKey)
        #expect(CRXPackage.webStoreKeyHash.count == 32)

        #expect(package.archive == Fixture.folder)
        let inner = try ZipArchive(package.archive)
        #expect(inner.commonRoot == "ext")

        // signed_header_data is SignedData with crx_id (field 1, 16 bytes).
        let crxID = Array(SHA256Digest.hash(Fixture.crxKey).prefix(16))
        let signedHeaderData: [UInt8] = [0x0a, 0x10] + crxID
        var expected = Array("CRX3 SignedData".utf8)
        expected.append(0)
        expected += [UInt8(signedHeaderData.count), 0, 0, 0]
        expected += signedHeaderData
        expected += [UInt8](Fixture.folder)
        #expect(package.signedMessage == Data(expected))
    }

    @Test func rejectsOtherFormats() {
        #expect(throws: ExtensionPackageError.crx2) { try CRXPackage(Fixture.crx2) }
        #expect(throws: ExtensionPackageError.notAPackage) { try CRXPackage(Fixture.folder) }
        #expect(throws: ExtensionPackageError.self) { try CRXPackage(Data(Fixture.crx.prefix(40))) }
        #expect(throws: ExtensionPackageError.self) { try CRXPackage(Data(Fixture.crx.prefix(10))) }
    }
}
