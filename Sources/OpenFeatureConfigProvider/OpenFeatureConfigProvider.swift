import Combine
import Configuration
import Foundation
import OpenFeature

public struct OpenFeatureConfigProvider: ConfigProvider, Sendable {
    public let providerName: String

    private let clientBox: OpenFeatureClientBox
    private let secretKeys: Set<String>

    public init(
        api: OpenFeatureAPI = .shared,
        clientName: String? = nil,
        clientVersion: String? = nil,
        providerName: String = "OpenFeature",
        secretKeys: Set<String> = []
    ) {
        self.providerName = providerName
        self.secretKeys = secretKeys
        self.clientBox = OpenFeatureClientBox(
            api: api,
            clientName: clientName,
            clientVersion: clientVersion
        )
    }

    public func value(forKey key: AbsoluteConfigKey, type: ConfigType) throws -> LookupResult {
        let encodedKey = key.components.joined(separator: ".")
        let isSecret = secretKeys.contains(encodedKey)

        switch type {
        case .bytes, .byteChunkArray:
            throw OpenFeatureConfigProviderError.unsupportedType(
                key: encodedKey,
                type: type
            )

        case .string:
            let details = clientBox.withClient { client in
                client.getStringDetails(key: encodedKey, defaultValue: "")
            }
            return try OpenFeatureConfigValueDecoding.decodeScalarResult(
                details: details,
                encodedKey: encodedKey,
                requested: type,
                isSecret: isSecret
            ) { .string($0) }

        case .bool:
            let details = clientBox.withClient { client in
                client.getBooleanDetails(key: encodedKey, defaultValue: false)
            }
            return try OpenFeatureConfigValueDecoding.decodeScalarResult(
                details: details,
                encodedKey: encodedKey,
                requested: type,
                isSecret: isSecret
            ) { .bool($0) }

        case .int:
            let details = clientBox.withClient { client in
                client.getIntegerDetails(key: encodedKey, defaultValue: 0)
            }
            return try OpenFeatureConfigValueDecoding.decodeScalarResult(
                details: details,
                encodedKey: encodedKey,
                requested: type,
                isSecret: isSecret
            ) { int64Val in
                guard let intVal = Int(exactly: int64Val) else {
                    throw OpenFeatureConfigProviderError.conversionFailed(
                        key: encodedKey,
                        requested: type,
                        actual: "scalarListMismatch"
                    )
                }
                return .int(intVal)
            }

        case .double:
            let details = clientBox.withClient { client in
                client.getDoubleDetails(key: encodedKey, defaultValue: 0.0)
            }
            return try OpenFeatureConfigValueDecoding.decodeScalarResult(
                details: details,
                encodedKey: encodedKey,
                requested: type,
                isSecret: isSecret
            ) { doubleVal in
                guard doubleVal.isFinite else {
                    throw OpenFeatureConfigProviderError.conversionFailed(
                        key: encodedKey,
                        requested: type,
                        actual: "scalarListMismatch"
                    )
                }
                return .double(doubleVal)
            }

        case .stringArray, .intArray, .doubleArray, .boolArray:
            let details = clientBox.withClient { client in
                client.getObjectDetails(key: encodedKey, defaultValue: .null)
            }
            return try OpenFeatureConfigValueDecoding.decodeObjectResult(
                details: details,
                encodedKey: encodedKey,
                requested: type,
                isSecret: isSecret
            )
        }
    }

    public func fetchValue(forKey key: AbsoluteConfigKey, type: ConfigType) async throws -> LookupResult {
        try value(forKey: key, type: type)
    }

    public func watchValue<Return>(
        forKey key: AbsoluteConfigKey,
        type: ConfigType,
        updatesHandler: nonisolated(nonsending) (
            _ updates: ConfigUpdatesAsyncSequence<Result<LookupResult, any Swift.Error>, Never>
        ) async throws -> Return
    ) async throws -> Return where Return: ~Copyable {
        let encodedKey = key.components.joined(separator: ".")
        let (stream, continuation) = AsyncStream.makeStream(
            of: Result<LookupResult, any Swift.Error>.self,
            bufferingPolicy: .bufferingNewest(1)
        )

        // Emit initial evaluation immediately
        do {
            let initial = try value(forKey: key, type: type)
            continuation.yield(.success(initial))
        } catch {
            continuation.yield(.failure(error))
        }

        let subscriptionBox = WatchSubscriptionBox()
        continuation.onTermination = { @Sendable _ in
            subscriptionBox.cancel()
        }

        let cancellable = clientBox.observe().sink { [weak subscriptionBox] event in
            guard let subscriptionBox, !subscriptionBox.isCancelledValue else { return }

            let shouldReevaluate: Bool
            switch event {
            case .configurationChanged(let details):
                if let flagsChanged = details?.flagsChanged {
                    shouldReevaluate = flagsChanged.contains(encodedKey)
                } else {
                    shouldReevaluate = true
                }
            case .ready, .error, .stale, .reconciling, .contextChanged:
                shouldReevaluate = true
            }

            guard shouldReevaluate else { return }

            do {
                let result = try self.value(forKey: key, type: type)
                continuation.yield(.success(result))
            } catch {
                continuation.yield(.failure(error))
            }
        }

        subscriptionBox.setCancellable(cancellable)

        defer {
            subscriptionBox.cancel()
            continuation.finish()
        }

        return try await updatesHandler(ConfigUpdatesAsyncSequence(stream))
    }

    public func snapshot() -> any ConfigSnapshot {
        OpenFeatureConfigSnapshot(providerName: providerName)
    }

    public func watchSnapshot<Return>(
        updatesHandler: nonisolated(nonsending) (
            _ updates: ConfigUpdatesAsyncSequence<any ConfigSnapshot, Never>
        ) async throws -> Return
    ) async throws -> Return where Return: ~Copyable {
        throw OpenFeatureConfigProviderError.snapshotsUnsupported
    }
}
