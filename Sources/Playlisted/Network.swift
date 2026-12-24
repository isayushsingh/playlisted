//
//  Network.swift
//  Playlisted
//
//  The app's only HTTP calls (artwork and lyrics lookups). Blocking: call off the main thread.
//

import Foundation

/// No disk cache or cookies: lookups (which songs you play) aren't kept in ~/Library/Caches.
private let session = URLSession(configuration: .ephemeral)

/// GETs `url` and returns the body of a 200 response, or nil on any failure, after `timeout`,
/// for anything but https, or for a body over 20 MB (covers are ~0.5 MB, lyrics a few KB).
func httpGet(_ url: URL, timeout: TimeInterval = 12) -> Data? {
    guard url.scheme == "https" else { return nil }
    var req = URLRequest(url: url, timeoutInterval: timeout)
    // Some public APIs (LRCLIB) ask clients to identify themselves. Generic, no personal details.
    req.setValue("Playlisted (open-source macOS app)", forHTTPHeaderField: "User-Agent")
    let done = DispatchSemaphore(value: 0)
    var body: Data?
    session.dataTask(with: req) { data, response, _ in
        if (response as? HTTPURLResponse)?.statusCode == 200, let data, data.count < 20_000_000 { body = data }
        done.signal()
    }.resume()
    done.wait()
    return body
}

/// GETs `url` and decodes the body as JSON.
func httpGetJSON(_ url: URL) -> Any? {
    httpGet(url).flatMap { try? JSONSerialization.jsonObject(with: $0) }
}
