import Configuration
import Foundation

public enum OpenFeatureConfigProviderError: Error, Sendable, Equatable,
    CustomStringConvertible, LocalizedError {
    case evaluationFailed(key: String, code: String, message: String?)
    case conversionFailed(key: String, requested: ConfigType, actual: String)
    case unsupportedType(key: String, type: ConfigType)
    case snapshotsUnsupported

    public var description: String {
        switch self {
        case .evaluationFailed(let key, let code, let message):
            if let message, !message.isEmpty {
                return "Evaluation failed for key '\(key)': \(code) (\(message))"
            } else {
                return "Evaluation failed for key '\(key)': \(code)"
            }
        case .conversionFailed(let key, let requested, let actual):
            return "Conversion failed for key '\(key)': requested \(requested.rawValue), but found \(actual)"
        case .unsupportedType(let key, let type):
            return "Unsupported configuration type '\(type.rawValue)' for key '\(key)'"
        case .snapshotsUnsupported:
            return "Snapshots are unsupported by OpenFeatureConfigProvider"
        }
    }

    public var errorDescription: String? {
        description
    }
}
