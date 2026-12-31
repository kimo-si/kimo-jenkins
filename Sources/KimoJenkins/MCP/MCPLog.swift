import Foundation
import MCP

actor MCPLog {
    // Keep one bounded snapshot in memory for continuation calls. Only Jenkins knows the raw
    // byte offset (ANSI removal and UTF-8 decoding can change the size of the displayed text).
    private var last: (address: String, number: Int, chunk: Jenkins.Chunk)?

    // Redact before splitting into pages so callers cannot skip a credential prefix.
    private static let sensitive = try! NSRegularExpression(
        pattern:
            #"(?im)(?:\b(?:authorization|cookie|set-cookie|[\w.-]*(?:token|password|passwd|secret|api[_-]?key))["']?[ \t]*[:=]|\b(?:bearer|basic)[ \t]+|https?://[^\s/]+:[^\s/]+@)[^\r\n]*"#
    )

    func read(_ api: Jenkins, number: Int, from: Int, errorsOnly: Bool) async throws -> Value {
        let previous = last.flatMap { snapshot in
            from > 1 && snapshot.address == api.address && snapshot.number == number ? snapshot.chunk : nil
        }
        let offset = previous?.next ?? 0
        var chunk = try await api.log(number, from: offset)
        if chunk.next < offset {
            chunk = try await api.log(number, from: 0)
        } else if let previous {
            chunk = Jenkins.Chunk(text: previous.text + chunk.text, next: chunk.next, more: chunk.more)
        }
        last = chunk.text.utf8.count <= 2 * 1024 * 1024 ? (api.address, number, chunk) : nil
        var text = chunk.text
        let account = api.connection.account
        for secret in [account.header, account.token] where !secret.isEmpty {
            text = text.replacingOccurrences(of: secret, with: "[REDACTED]")
        }
        text = Self.sensitive.stringByReplacingMatches(
            in: text, range: NSRange(text.startIndex..., in: text),
            withTemplate: "[REDACTED]")
        if text.contains("PRIVATE KEY-----") {
            var inside = false
            text = text.replacingOccurrences(of: "\r\n", with: "\n")
                .replacingOccurrences(of: "\r", with: "\n")
                .components(separatedBy: "\n").map { line in
                    if line.contains("-----BEGIN "), line.contains("PRIVATE KEY-----") { inside = true }
                    let safe = inside ? "[REDACTED]" : line
                    if line.contains("-----END "), line.contains("PRIVATE KEY-----") { inside = false }
                    return safe
                }.joined(separator: "\n")
        }
        var buffer = LogBuffer()
        buffer.append(text)
        let source = buffer.text as NSString
        let lines = buffer.lines
        func excerpt(_ line: LogBuffer.Line) -> String {
            let value = source.substring(with: line.range)
            return value.utf8.count > 2048 ? String(decoding: value.utf8.prefix(2048), as: UTF8.self) + "…" : value
        }
        var results = [Value]()
        var budget = 24000
        var next: Value = .null
        for line in lines.dropFirst(from - 1) where !errorsOnly || line.kind == .error {
            guard results.count < (errorsOnly ? 20 : 150), budget > 0 else {
                next = .int(line.number)
                break
            }
            let message = excerpt(line)
            var item: [String: Value] = ["line": .int(line.number), "message": .string(message)]
            budget -= message.utf8.count
            if errorsOnly {
                let context = lines[max(0, line.number - 3)..<min(lines.count, line.number + 2)].map(excerpt)
                budget -= context.reduce(0) { $0 + $1.utf8.count }
                item["context"] = .array(context.map(Value.string))
            }
            results.append(.object(item))
        }
        if next == .null && chunk.more {
            next = .int(max(1, lines.count + (buffer.text.hasSuffix("\n") ? 1 : 0)))
        }
        return .object([
            "buildNumber": .int(number), "nextLine": next, "moreData": .bool(chunk.more),
            errorsOnly ? "errors" : "lines": .array(results),
        ])
    }
}
