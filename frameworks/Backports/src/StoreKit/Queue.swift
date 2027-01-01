import Foundation

final class RevenantPaymentQueue: NSObject, SKPaymentTransactionObserver, SKProductsRequestDelegate, @unchecked Sendable {
    static let shared = RevenantPaymentQueue()

    private let lock = NSLock()
    private var observing = false
    private var productRequests: [ObjectIdentifier: (SKProductsRequest, CheckedContinuation<[SKProduct], Error>)] = [:]
    private var purchaseWaiters: [String: [CheckedContinuation<SKPaymentTransaction, Never>]] = [:]
    private var restoreWaiters: [CheckedContinuation<Void, Error>] = []
    private var listeners: [UUID: AsyncStream<VerificationResult<Transaction>>.Continuation] = [:]
    private var unfinished: [String: SKPaymentTransaction] = [:]

    func products(for identifiers: Set<String>) async throws -> [SKProduct] {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<[SKProduct], Error>) in
            let request = SKProductsRequest(productIdentifiers: identifiers)
            request.delegate = self
            lock.lock()
            productRequests[ObjectIdentifier(request)] = (request, continuation)
            lock.unlock()
            DispatchQueue.main.async {
                request.start()
            }
        }
    }

    func productsRequest(_ request: SKProductsRequest, didReceive response: SKProductsResponse) {
        lock.lock()
        let entry = productRequests.removeValue(forKey: ObjectIdentifier(request))
        lock.unlock()
        entry?.1.resume(returning: response.products)
    }

    func request(_ request: SKRequest, didFailWithError error: Error) {
        guard let productsRequest = request as? SKProductsRequest else {
            return
        }
        lock.lock()
        let entry = productRequests.removeValue(forKey: ObjectIdentifier(productsRequest))
        lock.unlock()
        entry?.1.resume(throwing: RevenantPaymentQueue.failure(error))
    }

    func start() {
        lock.lock()
        let attach = !observing
        observing = true
        lock.unlock()
        if attach {
            SKPaymentQueue.default().add(self)
        }
    }

    func purchase(_ payment: SKPayment) async -> SKPaymentTransaction {
        start()
        return await withCheckedContinuation { (continuation: CheckedContinuation<SKPaymentTransaction, Never>) in
            lock.lock()
            purchaseWaiters[payment.productIdentifier, default: []].append(continuation)
            lock.unlock()
            DispatchQueue.main.async {
                SKPaymentQueue.default().add(payment)
            }
        }
    }

    func restoreCompletedTransactions() async throws {
        start()
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            lock.lock()
            restoreWaiters.append(continuation)
            lock.unlock()
            DispatchQueue.main.async {
                SKPaymentQueue.default().restoreCompletedTransactions()
            }
        }
    }

    func paymentQueue(_ queue: SKPaymentQueue, updatedTransactions transactions: [SKPaymentTransaction]) {
        for transaction in transactions {
            switch transaction.transactionState {
            case .purchased:
                emit(Transaction.unverified(record(transaction)))
                resume(transaction)
            case .restored:
                emit(Transaction.unverified(record(transaction)))
            case .failed:
                resume(transaction)
                queue.finishTransaction(transaction)
            case .deferred:
                resume(transaction)
            case .purchasing:
                break
            @unknown default:
                break
            }
        }
    }

    func paymentQueueRestoreCompletedTransactionsFinished(_ queue: SKPaymentQueue) {
        lock.lock()
        let waiters = restoreWaiters
        restoreWaiters = []
        lock.unlock()
        for waiter in waiters {
            waiter.resume()
        }
    }

    func paymentQueue(_ queue: SKPaymentQueue, restoreCompletedTransactionsFailedWithError error: Error) {
        lock.lock()
        let waiters = restoreWaiters
        restoreWaiters = []
        lock.unlock()
        for waiter in waiters {
            waiter.resume(throwing: RevenantPaymentQueue.failure(error))
        }
    }

    func updates() -> AsyncStream<VerificationResult<Transaction>> {
        start()
        let (stream, continuation) = AsyncStream<VerificationResult<Transaction>>.makeStream()
        let id = UUID()
        lock.lock()
        listeners[id] = continuation
        lock.unlock()
        continuation.onTermination = { [weak self] _ in
            self?.remove(id)
        }
        return stream
    }

    func holdings() -> [Transaction] {
        SKPaymentQueue.default().transactions.compactMap { transaction in
            switch transaction.transactionState {
            case .purchased, .restored:
                return record(transaction)
            default:
                return nil
            }
        }
    }

    func finish(_ key: String) {
        lock.lock()
        let transaction = unfinished.removeValue(forKey: key)
        lock.unlock()
        if let transaction {
            SKPaymentQueue.default().finishTransaction(transaction)
        }
    }

    static func failure(_ error: Error) -> Error {
        if let urlError = error as? URLError {
            return StoreKitError.networkError(urlError)
        }
        return StoreKitError.systemError(error)
    }

    func record(_ transaction: SKPaymentTransaction) -> Transaction {
        let key = transaction.transactionIdentifier ?? UUID().uuidString
        lock.lock()
        unfinished[key] = transaction
        lock.unlock()
        return Transaction(transaction, key: key)
    }

    private func resume(_ transaction: SKPaymentTransaction) {
        let productID = transaction.payment.productIdentifier
        lock.lock()
        var waiters = purchaseWaiters[productID] ?? []
        let waiter = waiters.isEmpty ? nil : waiters.removeFirst()
        purchaseWaiters[productID] = waiters.isEmpty ? nil : waiters
        lock.unlock()
        waiter?.resume(returning: transaction)
    }

    private func emit(_ value: VerificationResult<Transaction>) {
        lock.lock()
        let targets = Array(listeners.values)
        lock.unlock()
        for target in targets {
            target.yield(value)
        }
    }

    private func remove(_ id: UUID) {
        lock.lock()
        listeners[id] = nil
        lock.unlock()
    }
}
