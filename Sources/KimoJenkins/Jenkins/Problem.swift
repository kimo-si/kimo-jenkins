import Foundation

struct Problem: LocalizedError, Sendable {
    let errorDescription: String?
    let status: Int?
    init(_ message: String, status: Int? = nil) {
        errorDescription = message
        self.status = status
    }
}
