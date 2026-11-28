import AppKit
import Foundation

/// Finds what's playing: Spotify first, then a video tab (YouTube, Netflix, …) in a browser.
/// Uses AppleScript, so macOS asks once per app ("MacRemoteHelper wants to control Spotify").
/// Apps that aren't running are never asked, so nothing gets launched.
final class NowPlayingService {
    /// Latest result. Read and written on the main queue.
    private(set) var current: NowPlaying?

    private let queue = DispatchQueue(label: "MacRemote.nowPlaying", qos: .utility)
    private var scripts: [String: NSAppleScript] = [:]  // only touched on `queue`
    private var artworkCache: (url: String, data: Data?)?
    private var isPolling = false

    private struct Browser {
        let bundleID: String
        let name: String
        let script: String
    }

    private static let spotifyID = "com.spotify.client"

    private static func chromiumScript(_ app: String) -> String {
        """
        tell application "\(app)"
            set out to ""
            set frontTab to ""
            try
                set t to active tab of front window
                set frontTab to (URL of t) & "\\t" & (title of t)
            end try
            repeat with w in windows
                repeat with t in tabs of w
                    set out to out & (URL of t) & "\\t" & (title of t) & "\\n"
                end repeat
            end repeat
            return frontTab & "\\n" & out
        end tell
        """
    }

    private static let browsers: [Browser] = [
        Browser(bundleID: "com.google.Chrome", name: "Chrome", script: chromiumScript("Google Chrome")),
        Browser(bundleID: "company.thebrowser.Browser", name: "Arc", script: chromiumScript("Arc")),
        Browser(bundleID: "com.brave.Browser", name: "Brave", script: chromiumScript("Brave Browser")),
        Browser(bundleID: "com.microsoft.edgemac", name: "Edge", script: chromiumScript("Microsoft Edge")),
        Browser(bundleID: "com.apple.Safari", name: "Safari", script: """
        tell application "Safari"
            set out to ""
            set frontTab to ""
            try
                set t to current tab of front window
                set frontTab to (URL of t) & "\\t" & (name of t)
            end try
            repeat with w in windows
                repeat with t in tabs of w
                    set out to out & (URL of t) & "\\t" & (name of t) & "\\n"
                end repeat
            end repeat
            return frontTab & "\\n" & out
        end tell
        """),
    ]

    private static let spotifyScript = """
    tell application "Spotify"
        set s to player state as string
        if s is "stopped" then return "stopped"
        set t to current track
        return s & "\\t" & (name of t) & "\\t" & (artist of t) & "\\t" & (artwork url of t)
    end tell
    """

    /// Refreshes `current` in the background and calls `completion` on the main queue when it changed.
    func refresh(completion: @escaping (Bool) -> Void) {
        guard !isPolling else { return }
        isPolling = true
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        queue.async { [weak self] in
            guard let self else { return }
            let result = self.lookUp(running: running)
            DispatchQueue.main.async {
                self.isPolling = false
                let changed = result != self.current
                self.current = result
                completion(changed)
            }
        }
    }

    // MARK: - Lookup (runs on `queue`)

    private func lookUp(running: Set<String>) -> NowPlaying? {
        var pausedSpotify: NowPlaying?
        if running.contains(Self.spotifyID), let spotify = spotifyTrack() {
            if spotify.isPlaying == true { return spotify }
            pausedSpotify = spotify
        }
        for browser in Self.browsers where running.contains(browser.bundleID) {
            if let video = videoTab(in: browser) { return video }
        }
        return pausedSpotify
    }

    private func spotifyTrack() -> NowPlaying? {
        guard let output = run(Self.spotifyScript, key: "spotify"), output != "stopped" else { return nil }
        let parts = output.components(separatedBy: "\t")
        guard parts.count >= 3, !parts[1].isEmpty else { return nil }
        let artURL = parts.count > 3 ? parts[3] : ""
        return NowPlaying(
            title: String(parts[1].prefix(80)),
            artist: parts[2].isEmpty ? nil : String(parts[2].prefix(60)),
            source: "Spotify",
            kind: .spotify,
            isPlaying: parts[0] == "playing",
            artwork: artwork(from: artURL)
        )
    }

    private func videoTab(in browser: Browser) -> NowPlaying? {
        guard let output = run(browser.script, key: browser.bundleID) else { return nil }
        let lines = output.components(separatedBy: "\n")
        // The first line is the front tab: prefer it when it is a video.
        for line in lines {
            let parts = line.components(separatedBy: "\t")
            guard parts.count >= 2, let match = Self.classify(url: parts[0], title: parts[1]) else { continue }
            return NowPlaying(
                title: String(match.title.prefix(80)),
                artist: nil,
                source: browser.name,
                kind: match.kind,
                isPlaying: nil,
                artwork: nil
            )
        }
        return nil
    }

    /// Recognises video and music sites and cleans up the tab title.
    static func classify(url: String, title rawTitle: String) -> (kind: MediaKind, title: String)? {
        guard let components = URLComponents(string: url), let host = components.host?.lowercased() else { return nil }
        let path = components.path.lowercased()
        var title = rawTitle.trimmingCharacters(in: .whitespaces)
        // "(3) Song – YouTube" → "Song"
        if title.hasPrefix("("), let close = title.firstIndex(of: ")"), title[title.index(after: title.startIndex)..<close].allSatisfy(\.isNumber) {
            title = String(title[title.index(after: close)...]).trimmingCharacters(in: .whitespaces)
        }
        func strip(_ suffixes: [String]) {
            for suffix in suffixes where title.hasSuffix(suffix) {
                title = String(title.dropLast(suffix.count)).trimmingCharacters(in: .whitespaces)
            }
        }

        let kind: MediaKind
        if host.hasSuffix("youtube.com") && (path.hasPrefix("/watch") || path.hasPrefix("/shorts") || path.hasPrefix("/live")) || host == "music.youtube.com" && path.hasPrefix("/watch") {
            strip([" - YouTube Music", " - YouTube"])
            kind = .youtube
        } else if host.hasSuffix("netflix.com") && path.hasPrefix("/watch") {
            kind = .netflix
        } else if host.hasSuffix("disneyplus.com") && (path.contains("/video") || path.contains("/play")) {
            strip([" | Disney+"])
            kind = .video
        } else if (host.hasSuffix("primevideo.com") || host.hasSuffix("amazon.com")) && path.contains("/detail") {
            strip([" - Prime Video", ": Prime Video"])
            kind = .video
        } else if host.hasSuffix("twitch.tv") && path.count > 1 {
            strip([" - Twitch"])
            kind = .video
        } else if host == "open.spotify.com" {
            strip([" | Spotify"])
            kind = .spotify
        } else if host.hasSuffix("soundcloud.com") && path.split(separator: "/").count >= 2 {
            strip([" | SoundCloud"])
            kind = .music
        } else {
            return nil
        }
        if title.isEmpty { title = host.replacingOccurrences(of: "www.", with: "") }
        return (kind, title)
    }

    private func run(_ source: String, key: String) -> String? {
        let script: NSAppleScript
        if let cached = scripts[key] {
            script = cached
        } else {
            guard let compiled = NSAppleScript(source: source) else { return nil }
            scripts[key] = compiled
            script = compiled
        }
        var error: NSDictionary?
        let result = script.executeAndReturnError(&error)
        guard error == nil else { return nil }
        return result.stringValue
    }

    // MARK: - Artwork

    /// Downloads the cover once per track and shrinks it to a tiny JPEG.
    private func artwork(from url: String) -> Data? {
        guard !url.isEmpty else { return nil }
        if let cache = artworkCache, cache.url == url { return cache.data }
        var data: Data?
        if let remote = URL(string: url), let raw = Self.download(remote) {
            data = Self.thumbnail(raw)
        }
        artworkCache = (url, data)
        return data
    }

    private static func download(_ url: URL) -> Data? {
        let semaphore = DispatchSemaphore(value: 0)
        var result: Data?
        var request = URLRequest(url: url)
        request.timeoutInterval = 5
        URLSession.shared.dataTask(with: request) { data, _, _ in
            result = data
            semaphore.signal()
        }.resume()
        _ = semaphore.wait(timeout: .now() + 6)
        return result
    }

    static func thumbnail(_ data: Data, side: Int = 56, limit: Int = 2000) -> Data? {
        guard let source = NSImage(data: data),
              let cg = source.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        guard let context = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        context.interpolationQuality = .high
        // Center-crop to a square.
        let w = CGFloat(cg.width), h = CGFloat(cg.height)
        let scale = CGFloat(side) / min(w, h)
        let drawRect = CGRect(x: (CGFloat(side) - w * scale) / 2, y: (CGFloat(side) - h * scale) / 2, width: w * scale, height: h * scale)
        context.draw(cg, in: drawRect)
        guard let small = context.makeImage() else { return nil }
        let rep = NSBitmapImageRep(cgImage: small)
        for quality in [0.7, 0.55, 0.4, 0.3] {
            if let jpeg = rep.representation(using: .jpeg, properties: [.compressionFactor: quality]), jpeg.count <= limit {
                return jpeg
            }
        }
        return nil
    }
}
