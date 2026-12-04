# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- `OpenFeatureConfigProvider`, a `ConfigProvider` backed by the OpenFeature Swift SDK 0.7.0 or newer.
- Scalar and homogeneous array reads, with overflow and non-finite checks.
- `watchValue` with an immediate initial value and updates filtered by changed flag keys.
- `secretKeys` to mark values as secret for diagnostics.
- Support for iOS 18, macOS 15, tvOS 18 and watchOS 11.

### Changed
- Depends on Apple's swift-configuration (1.2.1 or newer) directly instead of SwiftUIConfiguration,
  so the provider works with any `ConfigReader` and no longer waits for a SwiftUIConfiguration
  release.
