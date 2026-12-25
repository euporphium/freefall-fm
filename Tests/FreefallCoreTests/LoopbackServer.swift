import Foundation
import Network
import Synchronization

/// A one-shot stand-in for ElevenLabs on localhost.
final class LoopbackServer: Sendable {
    enum Behaviour {
        /// Reads one request and writes this response, then closes.
        case http(status: String, body: Data)
        /// Accepts a WebSocket and, once told to close the input, sends these messages.
        case socket(replies: [String])
    }

    private let listener: NWListener
    private let behaviour: Behaviour
    private let log = Mutex<[String]>([])
    private let connections = Mutex<[NWConnection]>([])

    /// Text the client sent: WebSocket messages, or the raw HTTP request.
    var received: [String] { log.withLock { $0 } }

    var baseURL: String { "http://127.0.0.1:\(listener.port!.rawValue)" }

    init(_ behaviour: Behaviour) async throws {
        self.behaviour = behaviour
        let parameters = NWParameters.tcp
        if case .socket = behaviour {
            parameters.defaultProtocolStack.applicationProtocols.insert(NWProtocolWebSocket.Options(), at: 0)
        }
        listener = try NWListener(using: parameters, on: .any)
        listener.newConnectionHandler = { [weak self] connection in
            guard let self else { return }
            connections.withLock { $0.append(connection) }
            connection.start(queue: .global())
            switch behaviour {
            case .http(let status, let body): serveHTTP(connection, status, body)
            case .socket(let replies): serveSocket(connection, replies)
            }
        }
        await withCheckedContinuation { (ready: CheckedContinuation<Void, Never>) in
            let resumed = Mutex(false)
            listener.stateUpdateHandler = { state in
                guard case .ready = state, resumed.withLock({ done in defer { done = true }; return !done })
                else { return }
                ready.resume()
            }
            listener.start(queue: .global())
        }
    }

    deinit {
        listener.cancel()
        connections.withLock { $0.forEach { $0.cancel() } }
    }

    private func serveHTTP(_ connection: NWConnection, _ status: String, _ body: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, _, _ in
            guard let self, let data else { return }
            log.withLock { $0.append(String(decoding: data, as: UTF8.self)) }
            let head = "HTTP/1.1 \(status)\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n"
            connection.send(content: Data(head.utf8) + body, completion: .contentProcessed { _ in })
        }
    }

    private func serveSocket(_ connection: NWConnection, _ replies: [String]) {
        connection.receiveMessage { [weak self] data, _, _, error in
            guard let self, let data, error == nil else { return }
            let text = String(decoding: data, as: UTF8.self)
            log.withLock { $0.append(text) }
            guard text.contains("close_socket") else { return serveSocket(connection, replies) }
            let text_ = NWConnection.ContentContext(
                identifier: "text", metadata: [NWProtocolWebSocket.Metadata(opcode: .text)])
            for reply in replies {
                connection.send(content: Data(reply.utf8), contentContext: text_, completion: .contentProcessed { _ in })
            }
        }
    }
}
