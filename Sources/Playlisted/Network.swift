//
//  Network.swift
//  Playlisted
//
//  The app's only HTTP calls (artwork and lyrics lookups). Blocking: call off the main thread.
//

import Foundation

/// GETs `url` and returns the body of a 200 response, or nil on any failure or after `timeout`.
func httpGet(_ url: URL, timeout: TimeInterval = 12) -> Data? {
    var req = URLRequest(url: url, timeoutInterval: timeout)
    // Some public APIs (LRCLIB) ask clients to identify themselves. Generic, no personal details.
    req.setValue("Playlisted (open-source macOS app)", forHTTPHeaderField: "User-Agent")
    let done = DispatchSemaphore(value: 0)
    var body: Data?
    URLSession.shared.dataTask(with: req) { data, response, _ in
        if (response as? HTTPURLResponse)?.statusCode == 200 { body = data }
        done.signal()
    }.resume()
    done.wait()
    return body
}

/// GETs `url` and decodes the body as JSON.
func httpGetJSON(_ url: URL) -> Any? {
    httpGet(url).flatMap { try? JSONSerialization.jsonObject(with: $0) }
}
