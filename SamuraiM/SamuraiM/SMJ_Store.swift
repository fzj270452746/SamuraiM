//
//  SMJ_Store.swift
//  Samurai Mahjong
//
//  A small Redux-like store. Holds the single app state, applies actions
//  through the pure reducer, and notifies subscribers on the main thread.
//  Subscribers receive (newState, oldState) so they can diff cheaply.
//

import Foundation

/// Deterministic, seedable RNG (SplitMix64) so deals are reproducible.
struct SMJ_SeededRNG: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed != 0 ? seed : 0x9E3779B97F4A7C15 }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

/// Observer token for unsubscribing.
final class SMJ_Subscription {
    let id = UUID()
    fileprivate weak var store: SMJ_Store?
    init(store: SMJ_Store) { self.store = store }
    func cancel() { store?.unsubscribe(id) }
}

final class SMJ_Store {

    /// Shared singleton — the app has exactly one state tree.
    static let shared = SMJ_Store()

    private(set) var state: SMJ_AppState {
        didSet { notify(old: oldValue) }
    }

    private var listeners: [UUID: (SMJ_AppState, SMJ_AppState) -> Void] = [:]

    /// Optional hook the coordinator installs to react to actions (side effects).
    var middleware: ((SMJ_Action, SMJ_AppState) -> Void)?

    init(initial: SMJ_AppState = SMJ_AppState()) {
        self.state = initial
    }

    /// Dispatch an action. Reducer runs first (pure), then middleware sees the
    /// action together with the resulting state so it can schedule follow-ups.
    func dispatch(_ action: SMJ_Action) {
        assert(Thread.isMainThread, "Dispatch must occur on the main thread")
        let new = SMJ_Reducer.reduce(state, action)
        state = new
        middleware?(action, new)
    }

    @discardableResult
    func subscribe(_ listener: @escaping (SMJ_AppState, SMJ_AppState) -> Void) -> SMJ_Subscription {
        let token = SMJ_Subscription(store: self)
        listeners[token.id] = listener
        // Fire once immediately with current state so subscribers can render.
        listener(state, state)
        return token
    }

    func unsubscribe(_ id: UUID) { listeners[id] = nil }

    private func notify(old: SMJ_AppState) {
        for listener in listeners.values { listener(state, old) }
    }
}
