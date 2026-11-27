# Security Policy

## Reporting Security Issues

Please do not report security issues in public issues. Use
[GitHub Security Advisories](https://github.com/stalkermv/SwiftUIConfigurationOpenFeature/security/advisories/new) instead.
I usually respond within a few days.

## Scope

Feature flags are not a secret store. Keys listed in `secretKeys` are marked secret for redaction in
diagnostics only; their values are not encrypted or otherwise protected.

## Dependencies

This package builds on [SwiftUIConfiguration](https://github.com/stalkermv/SwiftUIConfiguration),
Apple's [swift-configuration](https://github.com/apple/swift-configuration), and the [OpenFeature Swift SDK](https://github.com/open-feature/swift-sdk). Check their
security policies too.
