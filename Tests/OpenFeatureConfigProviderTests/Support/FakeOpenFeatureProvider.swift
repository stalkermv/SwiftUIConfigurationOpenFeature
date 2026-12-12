import Combine
import Foundation
import OpenFeature

final class FakeOpenFeatureProvider: FeatureProvider, @unchecked Sendable {
    struct Metadata: ProviderMetadata {
        var name: String? = "FakeOpenFeatureProvider"
    }

    var hooks: [any Hook] = []
    var metadata: ProviderMetadata = Metadata()

    private let lock = NSLock()
    private let eventHandler = EventHandler()

    private var values: [String: Value] = [:]
    private var variants: [String: String] = [:]
    private var reasons: [String: String] = [:]
    private var errorCodes: [String: ErrorCode] = [:]
    private var errorMessages: [String: String] = [:]
    private var storedLastContext: (any EvaluationContext)?
    private(set) var initializeCallCount = 0
    private(set) var onContextSetCallCount = 0

    private var storedActiveSubscriberCount = 0
    private var storedCancelCount = 0
    private var storedTotalSubscriberCount = 0
    private var storedStatus: ProviderStatus = .notReady
    private var storedStringEvaluationCount = 0

    var stringEvaluationCount: Int {
        lock.withLock {
            storedStringEvaluationCount
        }
    }

    var status: ProviderStatus {
        lock.withLock {
            storedStatus
        }
    }

    var lastContext: (any EvaluationContext)? {
        lock.withLock {
            storedLastContext
        }
    }

    var activeSubscriberCount: Int {
        lock.withLock {
            storedActiveSubscriberCount
        }
    }

    var cancelCount: Int {
        lock.withLock {
            storedCancelCount
        }
    }

    var totalSubscriberCount: Int {
        lock.withLock {
            storedTotalSubscriberCount
        }
    }

    func observe() -> AnyPublisher<ProviderEvent, Never> {
        lock.withLock {
            storedActiveSubscriberCount += 1
            storedTotalSubscriberCount += 1
        }
        return eventHandler.observe()
            .handleEvents(
                receiveCancel: { [weak self] in
                    self?.lock.withLock {
                        self?.storedActiveSubscriberCount -= 1
                        self?.storedCancelCount += 1
                    }
                }
            )
            .eraseToAnyPublisher()
    }

    func initialize(initialContext: (any EvaluationContext)?) -> Future<Void, Never> {
        Future { promise in
            self.lock.withLock {
                self.storedLastContext = initialContext
                self.initializeCallCount += 1
                self.storedStatus = .ready
            }
            self.eventHandler.send(.ready(nil))
            promise(.success(()))
        }
    }

    func onContextSet(
        oldContext: (any EvaluationContext)?,
        newContext: any EvaluationContext
    ) -> Future<Void, Never> {
        Future { promise in
            self.lock.withLock {
                self.storedLastContext = newContext
                self.onContextSetCallCount += 1
            }
            promise(.success(()))
        }
    }

    func setValue(
        _ value: Value,
        forKey key: String,
        variant: String? = nil,
        reason: String? = nil,
        errorCode: ErrorCode? = nil,
        errorMessage: String? = nil
    ) {
        lock.withLock {
            values[key] = value
            variants[key] = variant
            reasons[key] = reason
            errorCodes[key] = errorCode
            errorMessages[key] = errorMessage
        }
    }

    func removeValue(forKey key: String) {
        lock.withLock {
            values.removeValue(forKey: key)
            variants.removeValue(forKey: key)
            reasons.removeValue(forKey: key)
            errorCodes.removeValue(forKey: key)
            errorMessages.removeValue(forKey: key)
        }
    }

    func emitConfigurationChanged(flagsChanged: [String]? = nil) {
        eventHandler.send(.configurationChanged(ProviderEventDetails(flagsChanged: flagsChanged)))
    }

    func emitEvent(_ event: ProviderEvent) {
        eventHandler.send(event)
    }

    func getBooleanEvaluation(
        key: String,
        defaultValue: Bool,
        context: (any EvaluationContext)?
    ) throws -> ProviderEvaluation<Bool> {
        lock.withLock {
            storedLastContext = context

            if let errorCode = errorCodes[key] {
                return ProviderEvaluation(
                    value: defaultValue,
                    variant: variants[key],
                    reason: reasons[key] ?? (errorCode == .flagNotFound ? nil : Reason.error.rawValue),
                    errorCode: errorCode,
                    errorMessage: errorMessages[key]
                )
            }
            if let reason = reasons[key], reason == "error" {
                return ProviderEvaluation(
                    value: defaultValue,
                    variant: variants[key],
                    reason: "error",
                    errorCode: nil,
                    errorMessage: errorMessages[key]
                )
            }
            guard let value = values[key] else {
                return ProviderEvaluation(
                    value: defaultValue,
                    errorCode: .flagNotFound,
                    errorMessage: "Flag not found"
                )
            }
            guard case .boolean(let boolVal) = value else {
                return ProviderEvaluation(
                    value: defaultValue,
                    errorCode: .typeMismatch,
                    errorMessage: "Type mismatch"
                )
            }
            return ProviderEvaluation(
                value: boolVal,
                variant: variants[key],
                reason: reasons[key],
                errorCode: nil,
                errorMessage: errorMessages[key]
            )
        }
    }

    func getStringEvaluation(
        key: String,
        defaultValue: String,
        context: (any EvaluationContext)?
    ) throws -> ProviderEvaluation<String> {
        lock.withLock {
            storedLastContext = context
            storedStringEvaluationCount += 1

            if let errorCode = errorCodes[key] {
                return ProviderEvaluation(
                    value: defaultValue,
                    variant: variants[key],
                    reason: reasons[key] ?? (errorCode == .flagNotFound ? nil : Reason.error.rawValue),
                    errorCode: errorCode,
                    errorMessage: errorMessages[key]
                )
            }
            if let reason = reasons[key], reason == "error" {
                return ProviderEvaluation(
                    value: defaultValue,
                    variant: variants[key],
                    reason: "error",
                    errorCode: nil,
                    errorMessage: errorMessages[key]
                )
            }
            guard let value = values[key] else {
                return ProviderEvaluation(
                    value: defaultValue,
                    errorCode: .flagNotFound,
                    errorMessage: "Flag not found"
                )
            }
            guard case .string(let strVal) = value else {
                return ProviderEvaluation(
                    value: defaultValue,
                    errorCode: .typeMismatch,
                    errorMessage: "Type mismatch"
                )
            }
            return ProviderEvaluation(
                value: strVal,
                variant: variants[key],
                reason: reasons[key],
                errorCode: nil,
                errorMessage: errorMessages[key]
            )
        }
    }

    func getIntegerEvaluation(
        key: String,
        defaultValue: Int64,
        context: (any EvaluationContext)?
    ) throws -> ProviderEvaluation<Int64> {
        lock.withLock {
            storedLastContext = context

            if let errorCode = errorCodes[key] {
                return ProviderEvaluation(
                    value: defaultValue,
                    variant: variants[key],
                    reason: reasons[key] ?? (errorCode == .flagNotFound ? nil : Reason.error.rawValue),
                    errorCode: errorCode,
                    errorMessage: errorMessages[key]
                )
            }
            if let reason = reasons[key], reason == "error" {
                return ProviderEvaluation(
                    value: defaultValue,
                    variant: variants[key],
                    reason: "error",
                    errorCode: nil,
                    errorMessage: errorMessages[key]
                )
            }
            guard let value = values[key] else {
                return ProviderEvaluation(
                    value: defaultValue,
                    errorCode: .flagNotFound,
                    errorMessage: "Flag not found"
                )
            }
            guard case .integer(let intVal) = value else {
                return ProviderEvaluation(
                    value: defaultValue,
                    errorCode: .typeMismatch,
                    errorMessage: "Type mismatch"
                )
            }
            return ProviderEvaluation(
                value: intVal,
                variant: variants[key],
                reason: reasons[key],
                errorCode: nil,
                errorMessage: errorMessages[key]
            )
        }
    }

    func getDoubleEvaluation(
        key: String,
        defaultValue: Double,
        context: (any EvaluationContext)?
    ) throws -> ProviderEvaluation<Double> {
        lock.withLock {
            storedLastContext = context

            if let errorCode = errorCodes[key] {
                return ProviderEvaluation(
                    value: defaultValue,
                    variant: variants[key],
                    reason: reasons[key] ?? (errorCode == .flagNotFound ? nil : Reason.error.rawValue),
                    errorCode: errorCode,
                    errorMessage: errorMessages[key]
                )
            }
            if let reason = reasons[key], reason == "error" {
                return ProviderEvaluation(
                    value: defaultValue,
                    variant: variants[key],
                    reason: "error",
                    errorCode: nil,
                    errorMessage: errorMessages[key]
                )
            }
            guard let value = values[key] else {
                return ProviderEvaluation(
                    value: defaultValue,
                    errorCode: .flagNotFound,
                    errorMessage: "Flag not found"
                )
            }
            guard case .double(let dblVal) = value else {
                return ProviderEvaluation(
                    value: defaultValue,
                    errorCode: .typeMismatch,
                    errorMessage: "Type mismatch"
                )
            }
            return ProviderEvaluation(
                value: dblVal,
                variant: variants[key],
                reason: reasons[key],
                errorCode: nil,
                errorMessage: errorMessages[key]
            )
        }
    }

    func getObjectEvaluation(
        key: String,
        defaultValue: Value,
        context: (any EvaluationContext)?
    ) throws -> ProviderEvaluation<Value> {
        lock.withLock {
            storedLastContext = context

            if let errorCode = errorCodes[key] {
                return ProviderEvaluation(
                    value: defaultValue,
                    variant: variants[key],
                    reason: reasons[key] ?? (errorCode == .flagNotFound ? nil : Reason.error.rawValue),
                    errorCode: errorCode,
                    errorMessage: errorMessages[key]
                )
            }
            if let reason = reasons[key], reason == "error" {
                return ProviderEvaluation(
                    value: defaultValue,
                    variant: variants[key],
                    reason: "error",
                    errorCode: nil,
                    errorMessage: errorMessages[key]
                )
            }
            guard let value = values[key] else {
                return ProviderEvaluation(
                    value: defaultValue,
                    errorCode: .flagNotFound,
                    errorMessage: "Flag not found"
                )
            }
            return ProviderEvaluation(
                value: value,
                variant: variants[key],
                reason: reasons[key],
                errorCode: nil,
                errorMessage: errorMessages[key]
            )
        }
    }

    func track(key: String, context: (any EvaluationContext)?, details: (any TrackingEventDetails)?) throws {}
}
