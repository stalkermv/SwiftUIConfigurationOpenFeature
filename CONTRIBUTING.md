# Contributing to SwiftUIConfigurationOpenFeature

Thanks for taking a look!

## Found a Bug?

[Open an issue](https://github.com/stalkermv/SwiftUIConfigurationOpenFeature/issues/new) and describe:
- what you expected to happen
- what actually happened
- how to reproduce it

## Want to Contribute?

1. Fork and clone the repository.
2. Make your change, and add tests for new behavior.
3. Run the checks below.
4. Open a pull request.

## Running Builds and Tests

The package requires Swift 6.2 or newer and builds with complete strict concurrency checking:

```bash
swift package resolve
swift build -Xswiftc -strict-concurrency=complete
swift test --parallel -Xswiftc -strict-concurrency=complete
```

Make sure the tests pass without concurrency warnings before you open a pull request.

## Code Style

- Follow the Swift API Design Guidelines.
- Add `///` doc comments for public API.
- Match the style of the surrounding code.

## License

By contributing, you agree that your contributions are licensed under the MIT license.
