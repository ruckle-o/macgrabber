import AppKit

/// Quietly asks GitHub for the latest MacGrabber release: at launch, then every 24 hours.
/// It never downloads or installs anything, and problems (offline, rate limit, bad data) are
/// ignored. The status menu shows `available` when there is something newer.
final class UpdateChecker {
    struct Release: Equatable {
        let version: String
        let downloadURL: URL
    }

    static let latestReleaseURL = URL(string: "https://api.github.com/repos/ruckle-o/macgrabber/releases/latest")!
    static let interval: TimeInterval = 24 * 60 * 60

    /// The newer release, or nil when up to date, unknown or switched off. Main thread only.
    private(set) var available: Release?

    private let currentVersion: String
    private let url: URL
    private let session: URLSession
    private var timer: Timer?
    private var lastSuccess: Date?
    private var task: URLSessionDataTask?

    init(currentVersion: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0",
         url: URL = UpdateChecker.latestReleaseURL) {
        self.currentVersion = currentVersion
        self.url = url
        let c = URLSessionConfiguration.ephemeral   // no cookies or disk cache
        c.timeoutIntervalForRequest = 15
        session = URLSession(configuration: c)
    }

    /// Starts or stops checking to match the setting.
    func applySetting() {
        if Settings.checkForUpdates { start() } else { stop() }
    }

    private func start() {
        guard timer == nil else { return }
        check()
        // An hourly tick compares clock time, so sleep doesn't stretch the 24 hours and a
        // failed check (no network at launch, say) is retried within the hour.
        let t = Timer(timeInterval: 60 * 60, repeats: true) { [weak self] _ in self?.checkIfDue() }
        t.tolerance = 5 * 60
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
        task?.cancel()
        task = nil
        lastSuccess = nil
        available = nil
    }

    private func checkIfDue() {
        if let last = lastSuccess, Date().timeIntervalSince(last) < UpdateChecker.interval { return }
        check()
    }

    func check(completion: (() -> Void)? = nil) {
        task?.cancel()
        var req = URLRequest(url: url)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("MacGrabber", forHTTPHeaderField: "User-Agent")
        var this: URLSessionDataTask?
        this = session.dataTask(with: req) { [weak self] data, response, _ in
            let latest = (response as? HTTPURLResponse)?.statusCode == 200 ? data.flatMap(UpdateChecker.parse) : nil
            DispatchQueue.main.async {
                defer { completion?() }
                // Ignore an answer that arrives after the setting was switched off.
                guard let self = self, self.task === this else { return }
                self.task = nil
                guard let latest = latest else { return }   // fail quietly; keep what we knew
                self.lastSuccess = Date()
                self.available = UpdateChecker.isVersion(latest.version, newerThan: self.currentVersion) ? latest : nil
            }
        }
        task = this
        this?.resume()
    }

    // MARK: Parsing

    private struct Payload: Decodable {
        struct Asset: Decodable {
            let name: String
            let browser_download_url: String
        }
        let tag_name: String
        let html_url: String
        let assets: [Asset]?
    }

    /// The version and download link: the DMG if there is one, otherwise the release page.
    static func parse(_ data: Data) -> Release? {
        guard let p = try? JSONDecoder().decode(Payload.self, from: data) else { return nil }
        let version = p.tag_name.hasPrefix("v") ? String(p.tag_name.dropFirst()) : p.tag_name
        guard numbers(version) != nil else { return nil }
        let dmg = p.assets?.first { $0.name.lowercased().hasSuffix(".dmg") }.flatMap { trusted($0.browser_download_url) }
        guard let link = dmg ?? trusted(p.html_url) else { return nil }
        return Release(version: version, downloadURL: link)
    }

    /// Only links to this project's own pages on github.com are ever opened.
    private static func trusted(_ s: String) -> URL? {
        guard let u = URL(string: s), u.scheme == "https", u.host == "github.com",
              u.path.lowercased().hasPrefix("/ruckle-o/macgrabber/") else { return nil }
        return u
    }

    /// "1.10.2" → [1, 10, 2]; nil if any part isn't a number.
    private static func numbers(_ v: String) -> [Int]? {
        let parts = v.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        return parts.contains(nil) ? nil : parts.compactMap { $0 }
    }

    static func isVersion(_ a: String, newerThan b: String) -> Bool {
        guard let x = numbers(a), let y = numbers(b) else { return false }
        for i in 0..<max(x.count, y.count) {
            let l = i < x.count ? x[i] : 0, r = i < y.count ? y[i] : 0
            if l != r { return l > r }
        }
        return false
    }
}
