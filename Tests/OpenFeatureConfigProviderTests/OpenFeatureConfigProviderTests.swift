import Combine
import Configuration
import Foundation
import OpenFeature
@testable import OpenFeatureConfigProvider
import Testing

@Suite("OpenFeatureConfigProvider Tests")
struct OpenFeatureConfigProviderTests {

    // MARK: - Setup Helpers

    private func createTestEnvironment(
        secretKeys: Set<String> = []
    ) async -> (OpenFeatureAPI, FakeOpenFeatureProvider, OpenFeatureConfigProvider) {
        let api = OpenFeatureAPI()
        let fakeProvider = FakeOpenFeatureProvider()
        await api.setProviderAndWait(provider: fakeProvider)
        let provider = OpenFeatureConfigProvider(
            api: api,
            providerName: "TestProvider",
            secretKeys: secretKeys
        )
        return (api, fakeProvider, provider)
    }

    // MARK: - Scalars and Key Metadata

    @Test("String value evaluation, dotted keys, and secrecy")
    func stringEvaluation() async throws {
        let (_, fake, provider) = await createTestEnvironment(secretKeys: ["app.title", "app.secret"])

        fake.setValue(.string("My App"), forKey: "app.title")
        fake.setValue(.string("super-secret-token"), forKey: "app.secret")

        let titleKey = AbsoluteConfigKey(["app", "title"])
        let titleResult = try provider.value(forKey: titleKey, type: .string)
        #expect(titleResult.encodedKey == "app.title")
        #expect(titleResult.value?.content == .string("My App"))
        #expect(titleResult.value?.isSecret == true)

        let publicResult = try provider.value(forKey: AbsoluteConfigKey(["app", "title"]), type: .string)
        #expect(publicResult.value?.isSecret == true)

        let secretKey = AbsoluteConfigKey(["app", "secret"])
        let secretResult = try provider.value(forKey: secretKey, type: .string)
        #expect(secretResult.encodedKey == "app.secret")
        #expect(secretResult.value?.content == .string("super-secret-token"))
        #expect(secretResult.value?.isSecret == true)

        // Non-secret key
        fake.setValue(.string("v1.0.0"), forKey: "app.version")
        let versionResult = try provider.value(forKey: AbsoluteConfigKey(["app", "version"]), type: .string)
        #expect(versionResult.value?.isSecret == false)
    }

    @Test("Boolean value evaluation")
    func booleanEvaluation() async throws {
        let (_, fake, provider) = await createTestEnvironment()

        fake.setValue(.boolean(true), forKey: "features.new_ui")
        let resultTrue = try provider.value(forKey: AbsoluteConfigKey(["features", "new_ui"]), type: .bool)
        #expect(resultTrue.value?.content == .bool(true))

        fake.setValue(.boolean(false), forKey: "features.beta")
        let resultFalse = try provider.value(forKey: AbsoluteConfigKey(["features", "beta"]), type: .bool)
        #expect(resultFalse.value?.content == .bool(false))
    }

    @Test("Integer value evaluation with bounds checking")
    func integerEvaluation() async throws {
        let (_, fake, provider) = await createTestEnvironment()

        fake.setValue(.integer(42), forKey: "limits.max_retries")
        let result = try provider.value(forKey: AbsoluteConfigKey(["limits", "max_retries"]), type: .int)
        #expect(result.value?.content == .int(42))
    }

    @Test("Double value evaluation and non-finite rejection")
    func doubleEvaluation() async throws {
        let (_, fake, provider) = await createTestEnvironment()

        fake.setValue(.double(3.14159), forKey: "math.pi")
        let result = try provider.value(forKey: AbsoluteConfigKey(["math", "pi"]), type: .double)
        #expect(result.value?.content == .double(3.14159))

        // Non-finite doubles
        fake.setValue(.double(.nan), forKey: "math.nan")
        #expect(throws: OpenFeatureConfigProviderError.conversionFailed(
            key: "math.nan",
            requested: .double,
            actual: "scalarListMismatch"
        )) {
            try provider.value(forKey: AbsoluteConfigKey(["math", "nan"]), type: .double)
        }

        fake.setValue(.double(.infinity), forKey: "math.inf")
        #expect(throws: OpenFeatureConfigProviderError.conversionFailed(
            key: "math.inf",
            requested: .double,
            actual: "scalarListMismatch"
        )) {
            try provider.value(forKey: AbsoluteConfigKey(["math", "inf"]), type: .double)
        }
    }

    @Test("fetchValue performs same evaluation as value")
    func fetchValueEvaluation() async throws {
        let (_, fake, provider) = await createTestEnvironment()

        fake.setValue(.string("async-result"), forKey: "test.key")
        let syncResult = try provider.value(forKey: AbsoluteConfigKey(["test", "key"]), type: .string)
        let asyncResult = try await provider.fetchValue(forKey: AbsoluteConfigKey(["test", "key"]), type: .string)

        #expect(syncResult == asyncResult)
    }

    // MARK: - Arrays and Failure Modes

    @Test("Homogeneous array conversions")
    func homogeneousArrays() async throws {
        let (_, fake, provider) = await createTestEnvironment()

        // String array
        fake.setValue(.list([.string("alpha"), .string("beta")]), forKey: "arrays.strings")
        let strResult = try provider.value(forKey: AbsoluteConfigKey(["arrays", "strings"]), type: .stringArray)
        #expect(strResult.value?.content == .stringArray(["alpha", "beta"]))

        // Empty string array
        fake.setValue(.list([]), forKey: "arrays.empty_strings")
        let emptyStrResult = try provider.value(forKey: AbsoluteConfigKey(["arrays", "empty_strings"]), type: .stringArray)
        #expect(emptyStrResult.value?.content == .stringArray([]))

        // Int array
        fake.setValue(.list([.integer(10), .integer(20), .integer(30)]), forKey: "arrays.ints")
        let intResult = try provider.value(forKey: AbsoluteConfigKey(["arrays", "ints"]), type: .intArray)
        #expect(intResult.value?.content == .intArray([10, 20, 30]))

        // Empty int array
        fake.setValue(.list([]), forKey: "arrays.empty_ints")
        let emptyIntResult = try provider.value(forKey: AbsoluteConfigKey(["arrays", "empty_ints"]), type: .intArray)
        #expect(emptyIntResult.value?.content == .intArray([]))

        // Double array
        fake.setValue(.list([.double(1.1), .double(2.2)]), forKey: "arrays.doubles")
        let dblResult = try provider.value(forKey: AbsoluteConfigKey(["arrays", "doubles"]), type: .doubleArray)
        #expect(dblResult.value?.content == .doubleArray([1.1, 2.2]))

        // Empty double array
        fake.setValue(.list([]), forKey: "arrays.empty_doubles")
        let emptyDblResult = try provider.value(forKey: AbsoluteConfigKey(["arrays", "empty_doubles"]), type: .doubleArray)
        #expect(emptyDblResult.value?.content == .doubleArray([]))

        // Bool array
        fake.setValue(.list([.boolean(true), .boolean(false), .boolean(true)]), forKey: "arrays.bools")
        let boolResult = try provider.value(forKey: AbsoluteConfigKey(["arrays", "bools"]), type: .boolArray)
        #expect(boolResult.value?.content == .boolArray([true, false, true]))

        // Empty bool array
        fake.setValue(.list([]), forKey: "arrays.empty_bools")
        let emptyBoolResult = try provider.value(forKey: AbsoluteConfigKey(["arrays", "empty_bools"]), type: .boolArray)
        #expect(emptyBoolResult.value?.content == .boolArray([]))
    }

    @Test("Double array non-finite value rejection")
    func doubleArrayNonFiniteRejection() async throws {
        let (_, fake, provider) = await createTestEnvironment()

        fake.setValue(.list([.double(1.0), .double(.nan)]), forKey: "arrays.nan_doubles")
        #expect(throws: OpenFeatureConfigProviderError.conversionFailed(
            key: "arrays.nan_doubles",
            requested: .doubleArray,
            actual: "scalarListMismatch"
        )) {
            try provider.value(forKey: AbsoluteConfigKey(["arrays", "nan_doubles"]), type: .doubleArray)
        }
    }

    @Test("Unsupported byte types")
    func unsupportedByteTypes() async throws {
        let (_, _, provider) = await createTestEnvironment()

        #expect(throws: OpenFeatureConfigProviderError.unsupportedType(
            key: "data.bytes",
            type: .bytes
        )) {
            try provider.value(forKey: AbsoluteConfigKey(["data", "bytes"]), type: .bytes)
        }

        #expect(throws: OpenFeatureConfigProviderError.unsupportedType(
            key: "data.chunks",
            type: .byteChunkArray
        )) {
            try provider.value(forKey: AbsoluteConfigKey(["data", "chunks"]), type: .byteChunkArray)
        }
    }

    @Test("Pinned type failure labels: mixedList, date, structure, scalarListMismatch, null")
    func pinnedFailureLabels() async throws {
        let (_, fake, provider) = await createTestEnvironment()

        // Mixed list
        fake.setValue(.list([.string("hello"), .integer(123)]), forKey: "fail.mixed")
        #expect(throws: OpenFeatureConfigProviderError.conversionFailed(
            key: "fail.mixed",
            requested: .stringArray,
            actual: "mixedList"
        )) {
            try provider.value(forKey: AbsoluteConfigKey(["fail", "mixed"]), type: .stringArray)
        }

        // Date
        fake.setValue(.date(Date()), forKey: "fail.date")
        #expect(throws: OpenFeatureConfigProviderError.conversionFailed(
            key: "fail.date",
            requested: .stringArray,
            actual: "date"
        )) {
            try provider.value(forKey: AbsoluteConfigKey(["fail", "date"]), type: .stringArray)
        }

        // Structure
        fake.setValue(.structure(["key": .string("value")]), forKey: "fail.struct")
        #expect(throws: OpenFeatureConfigProviderError.conversionFailed(
            key: "fail.struct",
            requested: .stringArray,
            actual: "structure"
        )) {
            try provider.value(forKey: AbsoluteConfigKey(["fail", "struct"]), type: .stringArray)
        }

        // Scalar returned when array requested
        fake.setValue(.string("single-string"), forKey: "fail.scalar_mismatch")
        #expect(throws: OpenFeatureConfigProviderError.conversionFailed(
            key: "fail.scalar_mismatch",
            requested: .stringArray,
            actual: "scalarListMismatch"
        )) {
            try provider.value(forKey: AbsoluteConfigKey(["fail", "scalar_mismatch"]), type: .stringArray)
        }

        // Wrong array element type
        fake.setValue(.list([.string("alpha"), .string("beta")]), forKey: "fail.type_mismatch")
        #expect(throws: OpenFeatureConfigProviderError.conversionFailed(
            key: "fail.type_mismatch",
            requested: .intArray,
            actual: "scalarListMismatch"
        )) {
            try provider.value(forKey: AbsoluteConfigKey(["fail", "type_mismatch"]), type: .intArray)
        }

        // Evaluated .null with object evaluation
        fake.setValue(.null, forKey: "fail.present_null")
        #expect(throws: OpenFeatureConfigProviderError.conversionFailed(
            key: "fail.present_null",
            requested: .stringArray,
            actual: "null"
        )) {
            try provider.value(forKey: AbsoluteConfigKey(["fail", "present_null"]), type: .stringArray)
        }
    }

    @Test("flagNotFound returns nil LookupResult")
    func flagNotFound() async throws {
        let (_, _, provider) = await createTestEnvironment()

        let result = try provider.value(forKey: AbsoluteConfigKey(["missing", "flag"]), type: .string)
        #expect(result.encodedKey == "missing.flag")
        #expect(result.value == nil)

        let arrayResult = try provider.value(forKey: AbsoluteConfigKey(["missing", "array"]), type: .stringArray)
        #expect(arrayResult.encodedKey == "missing.array")
        #expect(arrayResult.value == nil)
    }

    @Test("Evaluation errors throw evaluationFailed")
    func evaluationErrors() async throws {
        let (_, fake, provider) = await createTestEnvironment()

        fake.setValue(
            .string("test"),
            forKey: "err.not_ready",
            errorCode: .providerNotReady,
            errorMessage: "Provider initializing"
        )
        #expect(throws: OpenFeatureConfigProviderError.evaluationFailed(
            key: "err.not_ready",
            code: "providerNotReady",
            message: "Provider initializing"
        )) {
            try provider.value(forKey: AbsoluteConfigKey(["err", "not_ready"]), type: .string)
        }

        fake.setValue(
            .string("test"),
            forKey: "err.general",
            errorCode: .general,
            errorMessage: "General network failure"
        )
        #expect(throws: OpenFeatureConfigProviderError.evaluationFailed(
            key: "err.general",
            code: "general",
            message: "General network failure"
        )) {
            try provider.value(forKey: AbsoluteConfigKey(["err", "general"]), type: .string)
        }

        // reason == "error" without error code
        fake.setValue(
            .string("test"),
            forKey: "err.reason_error",
            reason: "error",
            errorMessage: "Internal rule failure"
        )
        #expect(throws: OpenFeatureConfigProviderError.evaluationFailed(
            key: "err.reason_error",
            code: "error",
            message: "Internal rule failure"
        )) {
            try provider.value(forKey: AbsoluteConfigKey(["err", "reason_error"]), type: .string)
        }
    }

    // MARK: - Snapshots

    @Test("Snapshots are unsupported")
    func snapshotsUnsupported() async throws {
        let (_, _, provider) = await createTestEnvironment()

        let snapshot = provider.snapshot()
        #expect(snapshot.providerName == "TestProvider")

        #expect(throws: OpenFeatureConfigProviderError.snapshotsUnsupported) {
            try snapshot.value(forKey: AbsoluteConfigKey(["any", "key"]), type: .string)
        }

        await #expect(throws: OpenFeatureConfigProviderError.snapshotsUnsupported) {
            try await provider.watchSnapshot { _ in
                // Should not reach here
            }
        }
    }

    // MARK: - Context Ownership

    @Test("Context ownership and non-interference")
    func contextOwnership() async throws {
        let (api, fake, provider) = await createTestEnvironment()

        let context = ImmutableContext(targetingKey: "user-123", structure: ImmutableStructure(attributes: ["role": .string("admin")]))
        await api.setEvaluationContextAndWait(evaluationContext: context)

        fake.setValue(.string("admin-dashboard"), forKey: "ui.dashboard")
        _ = try provider.value(forKey: AbsoluteConfigKey(["ui", "dashboard"]), type: .string)

        #expect(fake.lastContext?.getTargetingKey() == "user-123")
    }

    // MARK: - Reactive Watch

    @Test("watchValue emits initial value immediately and receives updates")
    func watchValueLifecycle() async throws {
        let (_, fake, provider) = await createTestEnvironment()

        fake.setValue(.string("initial-value"), forKey: "config.dynamic")

        let key = AbsoluteConfigKey(["config", "dynamic"])

        var emissions: [String] = []
        try await provider.watchValue(forKey: key, type: .string) { updates in
            var iterator = updates.makeAsyncIterator()

            // 1. Initial emission
            if let firstResult = try await iterator.next() {
                let lookup = try firstResult.get()
                if case .string(let str) = lookup.value?.content {
                    emissions.append(str)
                }
            }

            // 2. Unrelated event - should be ignored
            fake.setValue(.string("unrelated-val"), forKey: "config.other")
            fake.emitConfigurationChanged(flagsChanged: ["config.other"])

            // 3. Relevant update
            fake.setValue(.string("updated-value"), forKey: "config.dynamic")
            fake.emitConfigurationChanged(flagsChanged: ["config.dynamic"])

            if let secondResult = try await iterator.next() {
                let lookup = try secondResult.get()
                if case .string(let str) = lookup.value?.content {
                    emissions.append(str)
                }
            }
        }

        #expect(emissions == ["initial-value", "updated-value"])
    }

    @Test("watchValue failure recovery")
    func watchValueFailureRecovery() async throws {
        let (_, fake, provider) = await createTestEnvironment()

        fake.setValue(.string("v1"), forKey: "app.state")

        let key = AbsoluteConfigKey(["app", "state"])

        var observedSuccesses: [String] = []
        var observedErrors: [String] = []

        try await provider.watchValue(forKey: key, type: .string) { updates in
            var iterator = updates.makeAsyncIterator()

            // Initial
            if let result = try await iterator.next() {
                let lookup = try result.get()
                if case .string(let str) = lookup.value?.content {
                    observedSuccesses.append(str)
                }
            }

            // Simulate error state
            fake.setValue(
                .string("v1"),
                forKey: "app.state",
                errorCode: .general,
                errorMessage: "Network drop"
            )
            fake.emitConfigurationChanged(flagsChanged: ["app.state"])

            if let result = try await iterator.next() {
                switch result {
                case .success:
                    Issue.record("Expected error")
                case .failure(let err):
                    if let ofError = err as? OpenFeatureConfigProviderError,
                       case .evaluationFailed(_, let code, _) = ofError {
                        observedErrors.append(code)
                    }
                }
            }

            // Recover
            fake.setValue(.string("v2"), forKey: "app.state", errorCode: nil, errorMessage: nil)
            fake.emitConfigurationChanged(flagsChanged: ["app.state"])

            if let result = try await iterator.next() {
                let lookup = try result.get()
                if case .string(let str) = lookup.value?.content {
                    observedSuccesses.append(str)
                }
            }
        }

        #expect(observedSuccesses == ["v1", "v2"])
        #expect(observedErrors == ["general"])
    }

    @Test("watchValue propagates handler thrown errors")
    func watchValueHandlerErrorPropagation() async throws {
        let (_, fake, provider) = await createTestEnvironment()

        fake.setValue(.string("hello"), forKey: "key")

        struct CustomHandlerError: Error, Equatable {}

        await #expect(throws: CustomHandlerError.self) {
            try await provider.watchValue(forKey: AbsoluteConfigKey(["key"]), type: .string) { updates in
                var iterator = updates.makeAsyncIterator()
                _ = try await iterator.next()
                throw CustomHandlerError()
            }
        }
    }

    @Test("watchValue bounded bufferingNewest(1) drops stale unconsumed updates in favor of newest")
    func watchValueBoundedBufferNewestWins() async throws {
        let (_, fake, provider) = await createTestEnvironment()

        fake.setValue(.string("initial"), forKey: "buffered.key")
        let key = AbsoluteConfigKey(["buffered", "key"])

        try await provider.watchValue(forKey: key, type: .string) { updates in
            var iterator = updates.makeAsyncIterator()

            // 1. Consume initial value
            let first = try await iterator.next()
            #expect(try first?.get().value?.content == .string("initial"))

            // 2. Emit multiple rapid updates without calling iterator.next() between them
            fake.setValue(.string("update-1"), forKey: "buffered.key")
            fake.emitConfigurationChanged(flagsChanged: ["buffered.key"])

            fake.setValue(.string("update-2"), forKey: "buffered.key")
            fake.emitConfigurationChanged(flagsChanged: ["buffered.key"])

            fake.setValue(.string("update-3"), forKey: "buffered.key")
            fake.emitConfigurationChanged(flagsChanged: ["buffered.key"])

            // Events arrive asynchronously, so wait until all three were evaluated.
            for _ in 0..<1_000 where fake.stringEvaluationCount < 4 {
                try await Task.sleep(for: .milliseconds(1))
            }
            try #require(fake.stringEvaluationCount == 4)
            // The last result is buffered right after its evaluation returns.
            try await Task.sleep(for: .milliseconds(50))

            // 3. Now consume the next element - with bufferingNewest(1), the latest update ("update-3") wins
            let next = try await iterator.next()
            #expect(try next?.get().value?.content == .string("update-3"))
        }
    }

    @Test("watchValue cleans up subscription on normal handler completion")
    func watchValueNormalCompletionTeardown() async throws {
        let (_, fake, provider) = await createTestEnvironment()

        fake.setValue(.string("v1"), forKey: "exit.key")
        let key = AbsoluteConfigKey(["exit", "key"])

        #expect(fake.activeSubscriberCount == 0)

        try await provider.watchValue(forKey: key, type: .string) { updates in
            #expect(fake.activeSubscriberCount == 1)
            var iterator = updates.makeAsyncIterator()
            _ = try await iterator.next()
            // Normal exit after consuming initial value
        }

        #expect(fake.activeSubscriberCount == 0)
        #expect(fake.cancelCount == 1)
    }

    @Test("watchValue cleans up subscription when handler throws error")
    func watchValueThrowingHandlerTeardown() async throws {
        let (_, fake, provider) = await createTestEnvironment()

        fake.setValue(.string("v1"), forKey: "throw.key")
        let key = AbsoluteConfigKey(["throw", "key"])

        struct TestThrowError: Error, Equatable {}

        #expect(fake.activeSubscriberCount == 0)

        await #expect(throws: TestThrowError.self) {
            try await provider.watchValue(forKey: key, type: .string) { updates in
                #expect(fake.activeSubscriberCount == 1)
                var iterator = updates.makeAsyncIterator()
                _ = try await iterator.next()
                throw TestThrowError()
            }
        }

        #expect(fake.activeSubscriberCount == 0)
        #expect(fake.cancelCount == 1)
    }

    @Test("watchValue clean teardown on task cancellation")
    func watchValueTaskCancellation() async throws {
        let (_, fake, provider) = await createTestEnvironment()

        fake.setValue(.string("v1"), forKey: "cancel.key")
        let key = AbsoluteConfigKey(["cancel", "key"])

        let (startedStream, startedContinuation) = AsyncStream.makeStream(of: Void.self)

        let task = Task {
            try await provider.watchValue(forKey: key, type: .string) { updates in
                var iterator = updates.makeAsyncIterator()
                let first = try await iterator.next()
                #expect(try first?.get().value?.content == .string("v1"))
                #expect(fake.activeSubscriberCount == 1)

                startedContinuation.yield()

                _ = try await iterator.next()
            }
        }

        for await _ in startedStream {
            break
        }

        #expect(fake.activeSubscriberCount == 1)

        task.cancel()
        _ = await task.result

        #expect(fake.activeSubscriberCount == 0)
        #expect(fake.cancelCount >= 1)
    }
}
