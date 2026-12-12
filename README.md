# SwiftUIConfigurationOpenFeature

[![Tests](https://github.com/stalkermv/SwiftUIConfigurationOpenFeature/actions/workflows/tests.yml/badge.svg)](https://github.com/stalkermv/SwiftUIConfigurationOpenFeature/actions/workflows/tests.yml)

An [OpenFeature](https://openfeature.dev) adapter for Apple's [swift-configuration](https://github.com/apple/swift-configuration). `OpenFeatureConfigProvider` is a `ConfigProvider`, so OpenFeature flags can be read through any `ConfigReader`. In a SwiftUI app, pair it with [SwiftUIConfiguration](https://github.com/stalkermv/SwiftUIConfiguration) to read the flags in views with `@Configuration`.

## Installation

Add the package to your `Package.swift`:

```swift
// swift-tools-version: 6.2
dependencies: [
    .package(url: "https://github.com/stalkermv/SwiftUIConfigurationOpenFeature.git", from: "0.1.0"),
]
```

Then add the product to your target:

```swift
.target(
    name: "MyApp",
    dependencies: [
        .product(name: "OpenFeatureConfigProvider", package: "SwiftUIConfigurationOpenFeature"),
    ]
)
```

The adapter depends on swift-configuration 1.2.1 or newer and the [OpenFeature Swift SDK](https://github.com/open-feature/swift-sdk) 0.7.0 or newer. Add [SwiftUIConfiguration](https://github.com/stalkermv/SwiftUIConfiguration) as well if you want to read the values in SwiftUI views.

## Platform Matrix

| Platform | Supported Version | Notes |
| :--- | :--- | :--- |
| **iOS** | iOS 18.0+ | Fully supported |
| **macOS** | macOS 15.0+ | Fully supported |
| **tvOS** | tvOS 18.0+ | Fully supported |
| **watchOS** | watchOS 11.0+ | Fully supported |
| **visionOS** | *Unavailable* | visionOS is not declared in OpenFeature Swift SDK `Package.swift` |

## Getting Started

### 1. Initialize OpenFeature and Register Provider

The host application owns provider registration, initialization, and evaluation context management:

```swift
import Configuration
import OpenFeature
import OpenFeatureConfigProvider

// 1. Initialize OpenFeature provider
let myProvider = MyCustomFeatureProvider()
await OpenFeatureAPI.shared.setProviderAndWait(provider: myProvider)

// 2. Set evaluation context if needed
let context = ImmutableContext(
    targetingKey: "user-123",
    structure: ImmutableStructure(attributes: ["tier": .string("premium")])
)
await OpenFeatureAPI.shared.setEvaluationContextAndWait(evaluationContext: context)

// 3. Create the adapter
let configProvider = OpenFeatureConfigProvider(
    providerName: "OpenFeature",
    secretKeys: ["auth.token"]
)

// 4. Create the configuration reader
let reader = ConfigReader(provider: configProvider)
```

### 2. Read values in SwiftUI views

With [SwiftUIConfiguration](https://github.com/stalkermv/SwiftUIConfiguration), wrap the reader in a `ConfigurationReaderReference` and declare the flags as entries:

```swift
import SwiftUIConfiguration

extension ConfigurationValues {
    @ConfigurationEntry
    var newCheckout: ConfigurationKey<Bool> = .init("feature.newCheckout", default: false)
}

ContentView()
    .configurationReader(ConfigurationReaderReference(reader))
```

## Value Conversion Contract

`OpenFeatureConfigProvider` maps `AbsoluteConfigKey` paths (joined by `.`) to OpenFeature flag keys:

- **`.string`**: Evaluates string flag details.
- **`.bool`**: Evaluates boolean flag details.
- **`.int`**: Evaluates integer (`Int64`) flag details, verifying bounds representation in Swift `Int`.
- **`.double`**: Evaluates double flag details, rejecting non-finite (`NaN`, `Infinity`) values.
- **`.stringArray`**, **`.intArray`**, **`.doubleArray`**, **`.boolArray`**: Evaluates object details expecting a homogeneous `Value.list`. Empty arrays are supported.
- **`.bytes`**, **`.byteChunkArray`**: Unsupported (`unsupportedType` error thrown; OpenFeature has no binary type).
- **Absent Flags**: `ErrorCode.flagNotFound` produces a successful `LookupResult` with a `nil` value.
- **Present `.null`**: Evaluated present `.null` objects throw `conversionFailed(key:..., requested:..., actual: "null")`.
- **Type Mismatches & Structures**: Date (`"date"`), structure (`"structure"`), mixed list (`"mixedList"`), and scalar/list mismatch (`"scalarListMismatch"`) throw `conversionFailed`.

## Reactive Watching

`watchValue` monitors a specific configuration key:

1. Emits the initial evaluation immediately upon invocation.
2. Subscribes to `OpenFeatureAPI.observe()` via Combine.
3. Filters `.configurationChanged` events by `flagsChanged` key lists so unrelated flag updates do not trigger unnecessary evaluations.
4. Yields non-fatal evaluation or conversion errors as `Result.failure` elements to keep the stream alive for subsequent recovery events.
5. Deterministically cancels Combine subscriptions and stream continuations upon task cancellation or handler exit.

## Snapshot Limitation

OpenFeature does not provide multi-key flag enumeration or atomic snapshotting primitives.

- `OpenFeatureConfigProvider.snapshot()` returns an `OpenFeatureConfigSnapshot` marker whose lookup method throws `OpenFeatureConfigProviderError.snapshotsUnsupported`.
- `OpenFeatureConfigProvider.watchSnapshot` throws `OpenFeatureConfigProviderError.snapshotsUnsupported` immediately before invoking its handler.

## Non-Secret Storage Warning

> [!WARNING]
> OpenFeature feature flags and client evaluations are **not** a secure secret-storage mechanism. Marking keys in `secretKeys` causes `ConfigValue.isSecret` to be `true` for diagnostic redaction and access reporting, but does not encrypt or protect values in memory or in upstream provider services.

## Capability Matrix

### Implemented

| Feature | Description |
| :--- | :--- |
| `ConfigProvider` conformance | Synchronous `value` and asynchronous `fetchValue` reads |
| Scalar types | `.string`, `.bool`, `.int` (with overflow check), `.double` (finite only) |
| Homogeneous array types | `.stringArray`, `.intArray`, `.doubleArray`, `.boolArray` |
| Reactive watching | `watchValue` with immediate initial emission, Combine bridging, and event filtering |
| Error classification | Equatable, sendable `OpenFeatureConfigProviderError` with stable pinned labels |
| `secretKeys` marking | Marks `ConfigValue.isSecret = true` for designated key paths |
| Thread safety | Private lock-protected reference boxes guaranteeing Swift 6.2 concurrency safety |
| Platform support | iOS 18.0+, macOS 15.0+, tvOS 18.0+, watchOS 11.0+ |

### Stubbed / Limited

| Feature | Limitation Details |
| :--- | :--- |
| `fetchValue` | Performs current evaluation without distinct network refresh (the OpenFeature client has no separate refresh call) |
| `snapshot()` / `watchSnapshot` | Explicitly unsupported (`snapshotsUnsupported` error thrown); no flag enumeration |
| OpenFeature metadata | Variants, reasons, evaluation context, and tracking remain owned by OpenFeature |
| visionOS | Unavailable: the upstream OpenFeature manifest does not declare visionOS |

### Not in Roadmap

| Feature | Rationale |
| :--- | :--- |
| Binary byte encodings | OpenFeature has no byte type; no arbitrary base64 convention is assumed |
| Provider implementations | Upstream OpenFeature provider plugins remain in their respective packages |
| Flag registry / enumeration | Out of scope for standard key-lookup config adapter |
| Persistence layer | Persistence belongs in provider backends, not the adapter layer |
| Demo application | The package is a library adapter |

## Requirements

- Swift 6.2 or newer (Xcode 26.2 or newer)
- iOS 18, macOS 15, tvOS 18, watchOS 11 (no visionOS, see the platform matrix)
- [swift-configuration](https://github.com/apple/swift-configuration) 1.2.1 or newer
- [OpenFeature Swift SDK](https://github.com/open-feature/swift-sdk) 0.7.0 or newer

## License

MIT. See [LICENSE](LICENSE).
