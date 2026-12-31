import CryptoKit
import Darwin
import Foundation

typealias Obj = [String: Any]

enum Release {
    static let version = "1.0.0-rc.2"
    static let folder = "TraceAlongSpace"
    static let helperName = "tracealong-mcp"

    static func library(create: Bool) throws -> URL {
        let fm = FileManager.default
        let url = try fm.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: create
        )
        .appendingPathComponent(folder, isDirectory: true)
        if create && !fm.fileExists(atPath: url.path) {
            try fm.createDirectory(
                at: url, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        }
        var st = stat()
        guard lstat(url.path, &st) == 0, st.st_uid == geteuid(), st.st_mode & S_IFMT == S_IFDIR,
            st.st_mode & 0o077 == 0
        else { throw Failure("请先打开应用。资料库必须是本人拥有的独立私有目录。") }
        return url
    }
}

struct Failure: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

func checkedText(_ raw: Any?, _ limit: Int = 5000, required: Bool = false, single: Bool = false) throws -> String {
    guard let text = (raw ?? "") as? String, text.count <= limit,
        !text.contains("\u{0}"), !(single && text.contains(where: { $0.isNewline }))
    else { throw Failure("请检查文字格式和长度，上限 \(limit) 字。") }
    let answer = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if required && answer.isEmpty { throw Failure("请填写必填内容。") }
    return answer
}

func sha(_ data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
}

func jsonObject<T: Encodable>(_ value: T) throws -> Any {
    try JSONSerialization.jsonObject(with: JSONEncoder().encode(value))
}

func utc(_ value: Date = Date()) -> String {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter.string(from: value)
}

func fold(_ name: String) -> String { name.precomposedStringWithCanonicalMapping.lowercased() }

struct Part: Codable, Equatable {
    let name: String
    let size: Int
    let hash: String
    let carried: Bool
}

struct Link: Codable, Hashable {
    var source: String
    var target: String
}

struct Review: Codable {
    var changed: [String]
    var affected: [String]
    var removed: [String]
    var reasons: [String]
    var confirmation: String
}

struct Snapshot: Codable {
    let number: Int
    let date: String
    let note: String
    let files: [Part]
    let storage: UUID
    let originalTitle: String
    let projectNote: String
    var round: Int?
    var review: Review?
}

struct Event: Codable {
    var id = UUID().uuidString
    var date = utc()
    var round: Int
    var kind: String
    var author: String
    var result: String
    var proof: String
    var next: String
    var shared: Bool
    var revision: Int
    var sentFiles: [String]?
    var delivery: Data?
    var requestID: String?
    var grantID: String?
}

struct ContextCard: Codable {
    var id = UUID().uuidString
    var kind: String
    var title: String
    var text: String
    var audiences: [String]
    var updated = utc()
}

struct Access: Codable {
    var id = UUID().uuidString
    var name: String
    var role: String
    var filenames: Bool
    var digest: String
    var created = utc()
    var lastRead: String?
    var lastWrite: String?
    var lastTool: String?
}

struct Assignment: Codable {
    var id = UUID().uuidString
    var title: String
    var principal: String
    var author: String
    var files: [String]
    var writes: [String]
    var uses: [String]
    var after: [String]
    var state: String
    var expires: TimeInterval
    var updated = utc()
    var message: String
    var checkedRevision: Int?
}

struct Backup: Codable {
    let storage: UUID
    let date: String
    let file: Part
}

struct Watch: Codable {
    var id = UUID().uuidString
    var name: String
    var path: String?
    var enabled: Bool
    var state: String
    var checked: String
    var shots: [Backup]
    var stamp: String?
    var periodStart: Int?
}

struct Details: Codable {
    var revision = 1
    var round = 1
    var summary = ""
    var log: [Event] = []
    var cards: [ContextCard] = []
    var grants: [Access] = []
    var jobs: [Assignment] = []
    var links: [Link] = []
    var watches: [Watch] = []
    var archived = false
    var pendingFiles: [String]?
    var memberIDs: [String]?
    var period: String?
    var autoKey: String?
    var workFolder: String?
    var importedID: String?
    var importedSignature: String?
}

struct Project: Codable {
    var id: String
    var title: String
    var note: String
    var updated: String
    var done: Bool
    var cover: Int
    var versions: [Snapshot]
    // Nil only during a legacy import from the read-only 0.1 format.
    var details: Details? = Details()

    var extra: Details {
        get { details ?? Details() }
        set { details = newValue }
    }

    mutating func log(
        _ kind: String, _ result: String, proof: String = "", next: String = "",
        author: String = "本人", shared: Bool = false, requestID: String? = nil, grantID: String? = nil
    ) {
        extra.revision += 1
        updated = utc()
        extra.log.append(
            Event(
                date: updated, round: extra.round, kind: kind, author: author, result: result,
                proof: proof, next: next, shared: shared, revision: extra.revision,
                requestID: requestID, grantID: grantID))
    }
}

struct Index: Codable {
    var format = 2
    var projects: [Project] = []
    var agents: [LongAgent]?
}

struct Portable: Codable {
    var product = "TraceAlong"
    var format = 2
    var exported = utc()
    var project: Project
}
