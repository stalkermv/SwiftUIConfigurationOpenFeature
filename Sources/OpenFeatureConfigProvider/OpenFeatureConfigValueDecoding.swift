import Configuration
import Foundation
import OpenFeature

enum OpenFeatureConfigValueDecoding {
    private enum ValueKind: Equatable {
        case boolean
        case string
        case integer
        case double
        case date
        case list
        case structure
        case null

        init(of value: Value) {
            switch value {
            case .boolean: self = .boolean
            case .string: self = .string
            case .integer: self = .integer
            case .double: self = .double
            case .date: self = .date
            case .list: self = .list
            case .structure: self = .structure
            case .null: self = .null
            }
        }
    }

    static func decodeScalarResult<T>(
        details: FlagEvaluationDetails<T>,
        encodedKey: String,
        requested: ConfigType,
        isSecret: Bool,
        transform: (T) throws -> ConfigContent
    ) throws -> LookupResult {
        if details.errorCode == .flagNotFound {
            return LookupResult(encodedKey: encodedKey, value: nil)
        }
        if let errorCode = details.errorCode {
            throw OpenFeatureConfigProviderError.evaluationFailed(
                key: encodedKey,
                code: String(describing: errorCode),
                message: details.errorMessage
            )
        }
        if details.reason == "error" {
            throw OpenFeatureConfigProviderError.evaluationFailed(
                key: encodedKey,
                code: "error",
                message: details.errorMessage
            )
        }

        let content = try transform(details.value)
        return LookupResult(
            encodedKey: encodedKey,
            value: ConfigValue(content, isSecret: isSecret)
        )
    }

    static func decodeObjectResult(
        details: FlagEvaluationDetails<Value>,
        encodedKey: String,
        requested: ConfigType,
        isSecret: Bool
    ) throws -> LookupResult {
        if details.errorCode == .flagNotFound {
            return LookupResult(encodedKey: encodedKey, value: nil)
        }
        if let errorCode = details.errorCode {
            throw OpenFeatureConfigProviderError.evaluationFailed(
                key: encodedKey,
                code: String(describing: errorCode),
                message: details.errorMessage
            )
        }
        if details.reason == "error" {
            throw OpenFeatureConfigProviderError.evaluationFailed(
                key: encodedKey,
                code: "error",
                message: details.errorMessage
            )
        }
        if details.value == .null {
            throw OpenFeatureConfigProviderError.conversionFailed(
                key: encodedKey,
                requested: requested,
                actual: "null"
            )
        }

        let content = try decodeArrayContent(
            value: details.value,
            encodedKey: encodedKey,
            requested: requested
        )
        return LookupResult(
            encodedKey: encodedKey,
            value: ConfigValue(content, isSecret: isSecret)
        )
    }

    private static func decodeArrayContent(
        value: Value,
        encodedKey: String,
        requested: ConfigType
    ) throws -> ConfigContent {
        switch value {
        case .date:
            throw OpenFeatureConfigProviderError.conversionFailed(
                key: encodedKey,
                requested: requested,
                actual: "date"
            )
        case .structure:
            throw OpenFeatureConfigProviderError.conversionFailed(
                key: encodedKey,
                requested: requested,
                actual: "structure"
            )
        case .null:
            throw OpenFeatureConfigProviderError.conversionFailed(
                key: encodedKey,
                requested: requested,
                actual: "null"
            )
        case .boolean, .string, .integer, .double:
            throw OpenFeatureConfigProviderError.conversionFailed(
                key: encodedKey,
                requested: requested,
                actual: "scalarListMismatch"
            )
        case .list(let elements):
            if elements.isEmpty {
                switch requested {
                case .stringArray:
                    return .stringArray([])
                case .intArray:
                    return .intArray([])
                case .doubleArray:
                    return .doubleArray([])
                case .boolArray:
                    return .boolArray([])
                default:
                    throw OpenFeatureConfigProviderError.conversionFailed(
                        key: encodedKey,
                        requested: requested,
                        actual: "scalarListMismatch"
                    )
                }
            }

            guard let firstKind = elements.first.map(ValueKind.init(of:)) else {
                throw OpenFeatureConfigProviderError.conversionFailed(
                    key: encodedKey,
                    requested: requested,
                    actual: "scalarListMismatch"
                )
            }

            if elements.contains(where: { ValueKind(of: $0) != firstKind }) {
                throw OpenFeatureConfigProviderError.conversionFailed(
                    key: encodedKey,
                    requested: requested,
                    actual: "mixedList"
                )
            }

            switch firstKind {
            case .string:
                guard requested == .stringArray else {
                    throw OpenFeatureConfigProviderError.conversionFailed(
                        key: encodedKey,
                        requested: requested,
                        actual: "scalarListMismatch"
                    )
                }
                let strings = elements.compactMap { element -> String? in
                    if case .string(let s) = element { return s }
                    return nil
                }
                return .stringArray(strings)

            case .integer:
                guard requested == .intArray else {
                    throw OpenFeatureConfigProviderError.conversionFailed(
                        key: encodedKey,
                        requested: requested,
                        actual: "scalarListMismatch"
                    )
                }
                var ints: [Int] = []
                ints.reserveCapacity(elements.count)
                for element in elements {
                    guard case .integer(let i64) = element, let intVal = Int(exactly: i64) else {
                        throw OpenFeatureConfigProviderError.conversionFailed(
                            key: encodedKey,
                            requested: requested,
                            actual: "scalarListMismatch"
                        )
                    }
                    ints.append(intVal)
                }
                return .intArray(ints)

            case .double:
                guard requested == .doubleArray else {
                    throw OpenFeatureConfigProviderError.conversionFailed(
                        key: encodedKey,
                        requested: requested,
                        actual: "scalarListMismatch"
                    )
                }
                var doubles: [Double] = []
                doubles.reserveCapacity(elements.count)
                for element in elements {
                    guard case .double(let d) = element, d.isFinite else {
                        throw OpenFeatureConfigProviderError.conversionFailed(
                            key: encodedKey,
                            requested: requested,
                            actual: "scalarListMismatch"
                        )
                    }
                    doubles.append(d)
                }
                return .doubleArray(doubles)

            case .boolean:
                guard requested == .boolArray else {
                    throw OpenFeatureConfigProviderError.conversionFailed(
                        key: encodedKey,
                        requested: requested,
                        actual: "scalarListMismatch"
                    )
                }
                let bools = elements.compactMap { element -> Bool? in
                    if case .boolean(let b) = element { return b }
                    return nil
                }
                return .boolArray(bools)

            case .date, .structure, .list, .null:
                throw OpenFeatureConfigProviderError.conversionFailed(
                    key: encodedKey,
                    requested: requested,
                    actual: "scalarListMismatch"
                )
            }
        }
    }
}
