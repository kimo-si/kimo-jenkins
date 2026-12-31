import Foundation

struct Build: Decodable, Identifiable, Sendable {
    struct Action: Decodable {
        struct Parameter: Decodable {
            let name: String?
            let value: String?
            init(from decoder: Decoder) throws {
                let fields = try decoder.container(keyedBy: Keys.self)
                name = try? fields.decode(String.self, forKey: .name)
                value = try? fields.decode(String.self, forKey: .value)
            }
            enum Keys: CodingKey { case name, value }
        }
        struct Cause: Decodable { let userName: String? }
        let causes: [Cause]?
        let parameters: [Parameter]?
    }
    struct Changes: Decodable {
        struct Entry: Decodable { let msg: String? }
        let items: [Entry]?
    }
    let changeSet: Changes?
    let changeSets: [Changes]?
    var author: String? { actions?.compactMap { $0.causes?.compactMap(\.userName).first }.first }
    var commit: String? {
        changeSet?.items?.first?.msg ?? changeSets?.first?.items?.first?.msg
    }
    let number: Int
    let building: Bool
    let result: String?
    let timestamp: Double
    let duration: Double
    let estimatedDuration: Double
    let queueId: Int?
    let actions: [Action]?
    var id: Int { number }
    var branch: String? { actions?.flatMap { $0.parameters ?? [] }.first { $0.name == "branch" }?.value }
    var date: Date { Date(timeIntervalSince1970: timestamp / 1000) }
    var finished: Bool { !building && result != nil }
    var status: String { finished ? (result ?? "") : "RUNNING" }
    func elapsed(at now: Date) -> Double { max(0, finished ? duration / 1000 : now.timeIntervalSince(date)) }
    func progress(at now: Date) -> Double? {
        if finished { return 1 }
        guard estimatedDuration > 0 else { return nil }
        return min(0.99, elapsed(at: now) * 1000 / estimatedDuration)
    }
    func time(at now: Date) -> String {
        Duration.seconds(elapsed(at: now)).formatted(.time(pattern: .minuteSecond(padMinuteToLength: 2)))
    }
}
