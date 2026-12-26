import Foundation

public struct AppReleaseInfo: Sendable, Identifiable {
    public var id: String { tagName }
    public let tagName: String
    public let name: String
    public let notes: String
    public let isPrerelease: Bool
    public let htmlURL: URL
    public let ipaDownloadURL: URL?
}

public actor UpdateChecker {
    private let repositorySlug: String
    private let session: URLSession

    public init(repositorySlug: String = "loakuos/NHClient", session: URLSession = .shared) {
        self.repositorySlug = repositorySlug
        self.session = session
    }

    public func checkForUpdate(includeBeta: Bool) async -> AppReleaseInfo? {
        guard let url = URL(string: "https://api.github.com/repos/\(repositorySlug)/releases") else {
            return nil
        }
        do {
            var request = URLRequest(url: url)
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let array = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
                return nil
            }
            let currentVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"

            for item in array {
                let isPre = item["prerelease"] as? Bool ?? false
                if isPre && !includeBeta { continue }
                guard let tag = item["tag_name"] as? String,
                      let htmlStr = item["html_url"] as? String,
                      let htmlURL = URL(string: htmlStr) else { continue }

                let normalizedRemote = tag.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
                guard normalizedRemote.compare(currentVersion, options: .numeric) == .orderedDescending else {
                    return nil
                }

                let assets = item["assets"] as? [[String: Any]] ?? []
                let ipaURL = assets.compactMap { asset -> URL? in
                    guard let name = asset["name"] as? String,
                          name.lowercased().hasSuffix(".ipa"),
                          let urlStr = asset["browser_download_url"] as? String else { return nil }
                    return URL(string: urlStr)
                }.first

                return AppReleaseInfo(
                    tagName: tag,
                    name: item["name"] as? String ?? tag,
                    notes: item["body"] as? String ?? "",
                    isPrerelease: isPre,
                    htmlURL: htmlURL,
                    ipaDownloadURL: ipaURL
                )
            }
            return nil
        } catch {
            await AppLogger.shared.warning("Update check failed: \(error.localizedDescription)")
            return nil
        }
    }
}
