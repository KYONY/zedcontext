import Foundation
import os

/// Thin os_log wrapper. Warnings on parse failure / unknown schema never crash (SC5).
enum Log {
    private static let logger = os.Logger(subsystem: "com.user.agentresourcecounter", category: "app")

    static func info(_ msg: String)  { logger.info("\(msg, privacy: .public)") }
    static func warn(_ msg: String)  { logger.warning("\(msg, privacy: .public)") }
    static func error(_ msg: String) { logger.error("\(msg, privacy: .public)") }
}
