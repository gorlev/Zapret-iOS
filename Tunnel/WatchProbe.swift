import Foundation
import Network

/// Opens a site the way the iPhone's apps do while the bypass is on: the name
/// goes to the encrypted DNS and the connection to tpws, by address. A name
/// handed to tpws would be looked up with the network's own DNS, which may be
/// blocked. The extension's sockets skip the tunnel, so tpws is a SOCKS proxy here.
nonisolated struct WatchProbe: Sendable {
    let socksPort: Int
    let dns: DNSChoice

    private var proxy: ProxyConfiguration {
        ProxyConfiguration(socksv5Proxy: .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: UInt16(socksPort))!))
    }

    /// Whether the site gives any HTTP answer. Nil: it has no address, or the
    /// address does not even connect, which no strategy changes.
    func open(_ host: String) async -> Bool? {
        let addresses: [String]
        // Without the encrypted DNS no app can open the site either.
        do { addresses = try await lookUp(host) } catch { return false }
        for address in addresses where await answers(host, at: address) { return true }
        for address in addresses where await connects(to: address) { return false }
        return nil
    }

    /// Whether the control site opens without tpws, so a strategy that breaks
    /// every site is not taken for missing internet.
    static func isOnline() async -> Bool {
        let session = URLSession(configuration: configuration())
        defer { session.invalidateAndCancel() }
        guard let url = URL(string: "https://\(StrategyWatch.controlSite)/") else { return false }
        return (try? await session.bytes(from: url)) != nil
    }

    // MARK: - Steps

    private static func configuration() -> URLSessionConfiguration {
        let config = URLSessionConfiguration.ephemeral
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        config.timeoutIntervalForRequest = 10
        config.timeoutIntervalForResource = 10
        return config
    }

    private struct DNSAnswer: Decodable {
        struct Record: Decodable { let type: Int; let data: String }
        let Answer: [Record]?
    }

    /// The site's first IPv4 and first IPv6 address.
    private func lookUp(_ host: String) async throws -> [String] {
        let config = Self.configuration()
        config.proxyConfigurations = [proxy]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let server = switch dns {
        case .cloudflare: "https://1.1.1.1/dns-query"
        case .google: "https://8.8.8.8/resolve"
        }
        var found: [String] = []
        for type in [1, 28] {
            var request = URLRequest(url: URL(string: server)!.appending(queryItems: [
                URLQueryItem(name: "name", value: host), URLQueryItem(name: "type", value: String(type)),
            ]))
            request.setValue("application/dns-json", forHTTPHeaderField: "Accept")
            let (data, _) = try await session.data(for: request)
            let records = try JSONDecoder().decode(DNSAnswer.self, from: data).Answer ?? []
            if let first = records.first(where: { $0.type == type }) { found.append(first.data) }
        }
        return found
    }

    /// Asks for the front page through tpws and waits for the first bytes of an answer.
    private func answers(_ host: String, at address: String) async -> Bool {
        let tls = NWProtocolTLS.Options()
        sec_protocol_options_set_tls_server_name(tls.securityProtocolOptions, host)
        sec_protocol_options_add_tls_application_protocol(tls.securityProtocolOptions, "http/1.1")
        let parameters = NWParameters(tls: tls)
        let context = NWParameters.PrivacyContext(description: "watch")
        context.proxyConfigurations = [proxy]
        parameters.setPrivacyContext(context)
        let request = "GET / HTTP/1.1\r\nHost: \(host)\r\nUser-Agent: Mozilla/5.0\r\nAccept: */*\r\nConnection: close\r\n\r\n"
        return await Self.run(NWConnection(host: NWEndpoint.Host(address), port: 443, using: parameters)) { connection, finish in
            connection.send(content: Data(request.utf8), completion: .idempotent)
            connection.receive(minimumIncompleteLength: 5, maximumLength: 512) { data, _, _, _ in
                finish(data?.starts(with: Data("HTTP/".utf8)) == true)
            }
        }
    }

    /// Whether the address takes connections at all, without tpws.
    private func connects(to address: String) async -> Bool {
        await Self.run(NWConnection(host: NWEndpoint.Host(address), port: 443, using: .tcp)) { _, finish in finish(true) }
    }

    /// Runs `ready` once connected. False after a failure, a cancel, or ten seconds.
    private static func run(_ connection: NWConnection,
                            ready: @escaping @Sendable (NWConnection, @escaping @Sendable (Bool) -> Void) -> Void) async -> Bool {
        let queue = DispatchQueue(label: "watch")
        let results = AsyncStream<Bool> { continuation in
            let finish: @Sendable (Bool) -> Void = { continuation.yield($0); continuation.finish() }
            continuation.onTermination = { _ in connection.cancel() }
            connection.stateUpdateHandler = { [weak connection] state in
                switch state {
                case .ready: if let connection { ready(connection, finish) }
                case .waiting, .failed, .cancelled: finish(false)
                default: break
                }
            }
            connection.start(queue: queue)
            queue.asyncAfter(deadline: .now() + 10) { finish(false) }
        }
        for await result in results { return result }
        return false
    }
}
