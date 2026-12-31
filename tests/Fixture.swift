import Foundation

// Only linked by the test runner. Always uses a system temporary directory.
@main
enum Fixture {
    static func main() throws {
        let args = CommandLine.arguments
        guard args.count == 3,
            args[1].hasPrefix("/tmp/TraceAlong-") || args[1].hasPrefix("/private/tmp/TraceAlong-")
        else { exit(1) }
        let root = URL(fileURLWithPath: args[1], isDirectory: true)
        let t = try TraceStore(root: root)
        if args[2] == "create" {
            guard try (t.run("list", [:])["projects"] as? [Obj])?.isEmpty == true else { exit(2) }
            let id = try t.run("create", ["title": "纸鸢", "note": "OWNER_ONLY"])["id"] as! String
            _ = try t.run("share", ["id": id, "summary": "供协作试验"])
            var tokens = [String: String]()
            for role in ["write", "read", "team"] {
                let grant = try t.run("grant", ["id": id, "name": role, "role": role, "confirm": true])
                tokens[role] = grant["token"] as? String
            }
            print(String(decoding: try JSONEncoder().encode(tokens), as: UTF8.self))
        } else if args[2] == "revoke" {
            let item = (try t.run("list", [:])["projects"] as! [Obj])[0]
            let id = item["id"] as! String
            let g = (item["grants"] as! [Obj]).first { $0["name"] as? String == "write" }!
            _ = try t.run("revoke", ["id": id, "grant": g["id"]!])
        } else {
            exit(2)
        }
    }
}
