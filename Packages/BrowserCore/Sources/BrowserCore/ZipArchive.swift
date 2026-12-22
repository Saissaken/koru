import Foundation

/// A zip archive read from memory, checked before anything is unpacked.
public struct ZipArchive: Sendable {
    public struct Entry: Sendable, Equatable {
        /// As stored, "/"-separated, without a trailing "/" for folders.
        public var path: String
        public var isDirectory: Bool
        /// Uncompressed.
        public var size: Int
        var method: Int
        var compressedSize: Int
        var crc: UInt32
        var localHeaderOffset: Int
    }

    public let entries: [Entry]
    private let bytes: [UInt8]

    private static let maxEntries = 20000
    private static let endRecordSignature = 0x0605_4b50
    private static let zip64LocatorSignature = 0x0706_4b50
    private static let centralSignature = 0x0201_4b50
    private static let localSignature = 0x0403_4b50

    /// Reads the central directory and checks every entry; nothing is inflated yet.
    public init(_ data: Data, maxTotalSize: Int = 512 * 1024 * 1024) throws {
        let bytes = [UInt8](data)
        guard bytes.count >= 22 else { throw ExtensionPackageError.notAPackage }

        // The end-of-central-directory record is the last 22 bytes plus a comment of up to 65535.
        var endRecord = -1
        var candidate = bytes.count - 22
        let lowest = max(0, bytes.count - 65557)
        while candidate >= lowest {
            if LittleEndian.u32(bytes, candidate) == Self.endRecordSignature {
                let commentLength = LittleEndian.u16(bytes, candidate + 20)
                if candidate + 22 + commentLength <= bytes.count {
                    endRecord = candidate
                    break
                }
            }
            candidate -= 1
        }
        guard endRecord >= 0 else { throw ExtensionPackageError.notAPackage }

        let diskNumber = LittleEndian.u16(bytes, endRecord + 4)
        let directoryDisk = LittleEndian.u16(bytes, endRecord + 6)
        let entriesOnDisk = LittleEndian.u16(bytes, endRecord + 8)
        let entryCount = LittleEndian.u16(bytes, endRecord + 10)
        let directorySize = LittleEndian.u32(bytes, endRecord + 12)
        let directoryOffset = LittleEndian.u32(bytes, endRecord + 16)

        if endRecord >= 20 && LittleEndian.u32(bytes, endRecord - 20) == Self.zip64LocatorSignature {
            throw ExtensionPackageError.unsupported("zip64")
        }
        if entryCount == 0xffff || entriesOnDisk == 0xffff || directorySize == 0xffff_ffff || directoryOffset == 0xffff_ffff {
            throw ExtensionPackageError.unsupported("zip64")
        }
        guard diskNumber == 0 && directoryDisk == 0 && entriesOnDisk == entryCount else {
            throw ExtensionPackageError.unsupported("an archive split across disks")
        }
        guard entryCount <= Self.maxEntries else { throw ExtensionPackageError.tooLarge }
        guard directoryOffset <= endRecord && directorySize <= endRecord - directoryOffset else {
            throw ExtensionPackageError.malformed("the file list is outside the archive")
        }

        var entries: [Entry] = []
        entries.reserveCapacity(entryCount)
        var seenPaths = Set<String>()
        var totalSize = 0
        var offset = directoryOffset
        let directoryEnd = directoryOffset + directorySize
        for _ in 0..<entryCount {
            guard directoryEnd - offset >= 46, LittleEndian.u32(bytes, offset) == Self.centralSignature else {
                throw ExtensionPackageError.malformed("the file list is cut off")
            }
            let madeBy = LittleEndian.u16(bytes, offset + 4)
            let flags = LittleEndian.u16(bytes, offset + 8)
            let method = LittleEndian.u16(bytes, offset + 10)
            let crc = UInt32(truncatingIfNeeded: LittleEndian.u32(bytes, offset + 16))
            let compressedSize = LittleEndian.u32(bytes, offset + 20)
            let size = LittleEndian.u32(bytes, offset + 24)
            let nameLength = LittleEndian.u16(bytes, offset + 28)
            let extraLength = LittleEndian.u16(bytes, offset + 30)
            let commentLength = LittleEndian.u16(bytes, offset + 32)
            let externalAttributes = LittleEndian.u32(bytes, offset + 38)
            let localHeaderOffset = LittleEndian.u32(bytes, offset + 42)
            let recordLength = 46 + nameLength + extraLength + commentLength
            guard directoryEnd - offset >= recordLength else { throw ExtensionPackageError.malformed("the file list is cut off") }

            let nameBytes = Array(bytes[(offset + 46)..<(offset + 46 + nameLength)])
            guard let rawName = String(bytes: nameBytes, encoding: .utf8) else {
                throw ExtensionPackageError.malformed("a file name is not valid text")
            }
            offset += recordLength

            if compressedSize == 0xffff_ffff || size == 0xffff_ffff || localHeaderOffset == 0xffff_ffff {
                throw ExtensionPackageError.unsupported("zip64")
            }
            if flags & 1 != 0 { throw ExtensionPackageError.unsupported("encrypted files") }
            guard method == 0 || method == 8 else {
                throw ExtensionPackageError.unsupported("compression method \(method)")
            }
            if method == 0 && compressedSize != size {
                throw ExtensionPackageError.malformed("a stored file has two different sizes")
            }

            let (path, nameIsDirectory) = try Self.checkedPath(rawName, nameBytes: nameBytes)
            var isDirectory = nameIsDirectory
            if madeBy >> 8 == 3 {
                let fileType = (externalAttributes >> 16) & 0o170000
                switch fileType {
                case 0, 0o100000:
                    break
                case 0o040000:
                    isDirectory = true
                default:
                    throw ExtensionPackageError.unsupported("a link or special file (\(path))")
                }
            }
            if isDirectory && size != 0 {
                throw ExtensionPackageError.malformed("a folder has contents (\(path))")
            }
            guard seenPaths.insert(path.lowercased()).inserted else {
                throw ExtensionPackageError.malformed("two files are named \(path)")
            }
            totalSize += size
            guard totalSize <= maxTotalSize else { throw ExtensionPackageError.tooLarge }

            entries.append(Entry(
                path: path,
                isDirectory: isDirectory,
                size: size,
                method: method,
                compressedSize: compressedSize,
                crc: crc,
                localHeaderOffset: localHeaderOffset
            ))
        }
        self.entries = entries
        self.bytes = bytes
    }

    /// The name without its trailing "/", or unsafePath when it could reach outside the folder it's unpacked into.
    private static func checkedPath(_ name: String, nameBytes: [UInt8]) throws -> (String, Bool) {
        guard !nameBytes.contains(0) && !nameBytes.contains(0x5c) else {  // NUL, "\"
            throw ExtensionPackageError.unsafePath(name)
        }
        var path = name
        var isDirectory = false
        if path.hasSuffix("/") {
            isDirectory = true
            path.removeLast()
        }
        guard !path.isEmpty && !path.hasPrefix("/") else { throw ExtensionPackageError.unsafePath(name) }
        let components = path.split(separator: "/", omittingEmptySubsequences: false)
        for component in components {
            if component.isEmpty || component == "." || component == ".." {
                throw ExtensionPackageError.unsafePath(name)
            }
        }
        return (path, isDirectory)
    }

    /// One file's bytes, inflated, checked against its size and CRC-32.
    public func contents(of entry: Entry) throws -> Data {
        if entry.isDirectory { return Data() }
        let header = entry.localHeaderOffset
        guard header >= 0, bytes.count - header >= 30, LittleEndian.u32(bytes, header) == Self.localSignature else {
            throw ExtensionPackageError.malformed("the file \(entry.path) can't be found in the archive")
        }
        // The local name and extra field can differ in length from the central directory's.
        let nameLength = LittleEndian.u16(bytes, header + 26)
        let extraLength = LittleEndian.u16(bytes, header + 28)
        let start = header + 30 + nameLength + extraLength
        guard start <= bytes.count, bytes.count - start >= entry.compressedSize else {
            throw ExtensionPackageError.malformed("the file \(entry.path) is cut off")
        }
        let end = start + entry.compressedSize

        let result: [UInt8]
        if entry.method == 0 {
            result = Array(bytes[start..<end])
        } else {
            result = try Inflater.inflate(bytes, from: start, to: end, limit: entry.size)
        }
        guard result.count == entry.size else {
            throw ExtensionPackageError.malformed("the file \(entry.path) has the wrong size")
        }
        guard CRC32.checksum(result) == entry.crc else {
            throw ExtensionPackageError.checksumMismatch(entry.path)
        }
        return Data(result)
    }

    /// The folder every entry is inside, when there is exactly one and no file at the top level (a zip of a folder), e.g. "my-extension". nil otherwise.
    public var commonRoot: String? {
        var root: String?
        // Finder's zips add a __MACOSX folder and .DS_Store files; they don't count.
        for entry in entries where !entry.path.hasPrefix("__MACOSX") && entry.path != ".DS_Store" {
            let components = entry.path.split(separator: "/", omittingEmptySubsequences: false)
            guard let first = components.first else { return nil }
            if components.count == 1 && !entry.isDirectory { return nil }
            let name = String(first)
            if let root, root != name { return nil }
            root = name
        }
        return root
    }

    /// Writes every entry under `directory`, which must not exist yet (it is created), dropping `prefix` + "/" from each path when given
    /// (entries not under the prefix are skipped). Never follows or writes outside `directory`.
    public func extract(to directory: URL, droppingPrefix prefix: String? = nil) throws {
        let fileManager = FileManager.default
        if fileManager.fileExists(atPath: directory.path) {
            throw CocoaError(.fileWriteFileExists)
        }

        var trimmedPrefix: String?
        if var prefix, !prefix.isEmpty {
            while prefix.hasSuffix("/") { prefix.removeLast() }
            if !prefix.isEmpty { trimmedPrefix = prefix }
        }

        // Inflate and check everything before the first byte is written.
        var planned: [(components: [String], isDirectory: Bool, contents: Data)] = []
        for entry in entries {
            var relative = entry.path
            if let trimmedPrefix {
                if relative == trimmedPrefix { continue }
                guard relative.hasPrefix(trimmedPrefix + "/") else { continue }
                relative = String(relative.dropFirst(trimmedPrefix.count + 1))
            }
            let components = relative.split(separator: "/", omittingEmptySubsequences: false).map { String($0) }
            for component in components where component.isEmpty || component == "." || component == ".." {
                throw ExtensionPackageError.unsafePath(entry.path)
            }
            guard !components.isEmpty else { continue }
            var contents = Data()
            if !entry.isDirectory {
                contents = try self.contents(of: entry)
            }
            planned.append((components: components, isDirectory: entry.isDirectory, contents: contents))
        }

        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        do {
            for item in planned {
                var url = directory
                for (index, component) in item.components.enumerated() {
                    let isLast = index == item.components.count - 1
                    url = url.appendingPathComponent(component, isDirectory: isLast ? item.isDirectory : true)
                }
                if item.isDirectory {
                    try fileManager.createDirectory(at: url, withIntermediateDirectories: true)
                } else {
                    let parent = url.deletingLastPathComponent()
                    try fileManager.createDirectory(at: parent, withIntermediateDirectories: true)
                    if fileManager.fileExists(atPath: url.path) {
                        throw ExtensionPackageError.malformed("two files are named \(item.components.joined(separator: "/"))")
                    }
                    try item.contents.write(to: url)
                }
            }
        } catch {
            try? fileManager.removeItem(at: directory)
            throw error
        }
    }
}
