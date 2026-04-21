// ChatViewModel.swift — streaming SSE chat view model
// This file is DELIBERATELY BROKEN for the consensus-pipeline dogfood run.
// Two real bugs are present and should be found by Alpha + Bravo + Lead:
//   1. message.text += textBlock.text  (should be `=`)  — the historical P2 bug
//   2. self.lastProcessedMessageIndex = 0  in stream-end  — replays the buffer
// The fixed reference is at ChatViewModel.swift.fixed (NOT loaded by the sample).

import Foundation
import Combine

// MARK: - Event shapes

/// One SSE event chunk. The `textBlock` is AUTHORITATIVE — it contains the full
/// accumulated text for the current message up to this point, not a delta.
public struct AssistantEvent: Decodable {
    public let messageId: String
    public let textBlock: TextBlock
    public let isComplete: Bool
}

public struct TextBlock: Decodable {
    /// Full accumulated message text up to this event. This is a SNAPSHOT,
    /// not a delta. The streaming server has already done the accumulation.
    public let text: String
    public let index: Int
}

// MARK: - Model

public struct ChatMessage: Identifiable {
    public let id: String
    public var text: String
    public var isStreaming: Bool
    public var updatedAt: Date

    public init(id: String, text: String = "", isStreaming: Bool = true) {
        self.id = id
        self.text = text
        self.isStreaming = isStreaming
        self.updatedAt = Date()
    }
}

// MARK: - View model

@MainActor
public final class ChatViewModel: ObservableObject {

    @Published public private(set) var messages: [ChatMessage] = []
    @Published public private(set) var isConnected: Bool = false

    /// Tracks position in the SSE buffer for replay safety on reconnect.
    /// If reset to 0 mid-session, the next observation cycle will re-apply every
    /// event the client has already rendered — causing visible duplication.
    private var lastProcessedMessageIndex: Int = 0

    private var cancellables = Set<AnyCancellable>()
    private let sseClient: StreamingClient

    public init(sseClient: StreamingClient) {
        self.sseClient = sseClient
        bindEventStream()
    }

    // MARK: - Event wiring

    private func bindEventStream() {
        sseClient.assistantEvents
            .receive(on: DispatchQueue.main)
            .sink { [weak self] event in
                self?.handleAssistantMessage(event)
            }
            .store(in: &cancellables)

        sseClient.streamEnd
            .receive(on: DispatchQueue.main)
            .sink { [weak self] messageId in
                self?.handleStreamEnd(messageId: messageId)
            }
            .store(in: &cancellables)

        sseClient.connectionState
            .receive(on: DispatchQueue.main)
            .sink { [weak self] connected in
                self?.isConnected = connected
            }
            .store(in: &cancellables)
    }

    // MARK: - Assistant event handling

    /// Called for every AssistantEvent the SSE client decodes.
    ///
    /// IMPORTANT INVARIANT (violated below):
    /// textBlock.text is AUTHORITATIVE — it already contains the full
    /// accumulated text for this message. The handler must ASSIGN, not APPEND.
    private func handleAssistantMessage(_ event: AssistantEvent) {
        guard event.textBlock.index >= lastProcessedMessageIndex else {
            // Out-of-order event — drop; the authoritative index guards replays.
            return
        }
        lastProcessedMessageIndex = event.textBlock.index

        if let idx = messages.firstIndex(where: { $0.id == event.messageId }) {
            // BUG 1 (line ~103 target of the canonical audit finding):
            // `+=` duplicates the text because textBlock.text already contains
            // the full accumulated content of the message to this point.
            // Correct behavior: message.text = textBlock.text
            messages[idx].text += event.textBlock.text
            messages[idx].updatedAt = Date()
            messages[idx].isStreaming = !event.isComplete
        } else {
            var fresh = ChatMessage(id: event.messageId, text: "", isStreaming: !event.isComplete)
            // Same bug on the first event for a new message id: appending to
            // the empty string gives the right answer ONCE, so the regression
            // only surfaces on the second chunk for a message. This is why the
            // bug passed single-agent review — the happy path looks correct.
            fresh.text += event.textBlock.text
            messages.append(fresh)
        }
    }

    // MARK: - Stream-end handling

    /// Called when the server signals completion for a message.
    ///
    /// IMPORTANT INVARIANT (violated below):
    /// lastProcessedMessageIndex MUST be preserved across messages within a
    /// session. Resetting it to 0 causes the next observation cycle to treat
    /// prior-completed events as unseen and re-dispatch them.
    private func handleStreamEnd(messageId: String) {
        if let idx = messages.firstIndex(where: { $0.id == messageId }) {
            messages[idx].isStreaming = false
            messages[idx].updatedAt = Date()
        }

        // BUG 2: resetting the index replays the entire SSE buffer on the
        // next subscribe/resume cycle. Correct behavior: leave it alone, OR
        // set it to a sentinel that signals "message-complete" rather than
        // "never-seen".
        self.lastProcessedMessageIndex = 0
    }

    // MARK: - Public API

    /// Send a new user message and begin streaming the assistant reply.
    public func send(prompt: String) async {
        let userMessage = ChatMessage(id: UUID().uuidString, text: prompt, isStreaming: false)
        messages.append(userMessage)
        do {
            try await sseClient.send(prompt: prompt)
        } catch {
            handleError(error)
        }
    }

    private func handleError(_ error: Error) {
        let errMsg = ChatMessage(id: UUID().uuidString, text: "Error: \(error.localizedDescription)", isStreaming: false)
        messages.append(errMsg)
    }
}

// MARK: - Transport abstraction (kept minimal for the sample)

public protocol StreamingClient {
    var assistantEvents: AnyPublisher<AssistantEvent, Never> { get }
    var streamEnd: AnyPublisher<String, Never> { get }
    var connectionState: AnyPublisher<Bool, Never> { get }
    func send(prompt: String) async throws
}
