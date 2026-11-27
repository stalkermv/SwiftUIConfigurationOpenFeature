import Configuration

public struct OpenFeatureConfigSnapshot: ConfigSnapshot, Sendable {
    public let providerName: String

    public init(providerName: String) {
        self.providerName = providerName
    }

    public func value(forKey key: AbsoluteConfigKey, type: ConfigType) throws -> LookupResult {
        throw OpenFeatureConfigProviderError.snapshotsUnsupported
    }
}
