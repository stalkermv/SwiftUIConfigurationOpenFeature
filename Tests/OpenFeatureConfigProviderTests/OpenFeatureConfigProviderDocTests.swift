import Configuration
import OpenFeature
import OpenFeatureConfigProvider
import SwiftUIConfiguration
import Testing

@Suite("Public Boundary and Doc Fixture Tests")
struct OpenFeatureConfigProviderDocTests {
    @Test("Public boundary compile fixture")
    func publicBoundaryCompileFixture() async throws {
        let api = OpenFeatureAPI()
        let provider = OpenFeatureConfigProvider(
            api: api,
            clientName: "docClient",
            clientVersion: "1.0.0",
            providerName: "DocProvider",
            secretKeys: ["api.key"]
        )

        #expect(provider.providerName == "DocProvider")

        let snapshot = provider.snapshot()
        #expect(snapshot.providerName == "DocProvider")

        let reader = ConfigReader(provider: provider)
        _ = reader

        let error = OpenFeatureConfigProviderError.evaluationFailed(
            key: "test.key",
            code: "providerNotReady",
            message: "Not ready"
        )
        #expect(error.description.contains("test.key"))
    }
}
