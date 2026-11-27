import Combine
import Foundation
import OpenFeature

final class OpenFeatureClientBox: @unchecked Sendable {
    private let lock = NSLock()
    private let api: OpenFeatureAPI
    private let client: Client

    init(api: OpenFeatureAPI, clientName: String?, clientVersion: String?) {
        self.api = api
        if clientName != nil || clientVersion != nil {
            self.client = api.getClient(name: clientName, version: clientVersion)
        } else {
            self.client = api.getClient()
        }
    }

    func withClient<R>(_ body: (Client) throws -> R) rethrows -> R {
        try lock.withLock {
            try body(client)
        }
    }

    func observe() -> AnyPublisher<ProviderEvent, Never> {
        lock.withLock {
            api.observe()
        }
    }
}

final class WatchSubscriptionBox: @unchecked Sendable {
    private let lock = NSLock()
    private var cancellable: AnyCancellable?
    private var isCancelled = false

    func setCancellable(_ cancellable: AnyCancellable) {
        let shouldCancel = lock.withLock { () -> Bool in
            if isCancelled {
                return true
            } else {
                self.cancellable = cancellable
                return false
            }
        }
        if shouldCancel {
            cancellable.cancel()
        }
    }

    func cancel() {
        let existing = lock.withLock { () -> AnyCancellable? in
            let c = cancellable
            cancellable = nil
            isCancelled = true
            return c
        }
        existing?.cancel()
    }

    var isCancelledValue: Bool {
        lock.withLock {
            isCancelled
        }
    }
}
