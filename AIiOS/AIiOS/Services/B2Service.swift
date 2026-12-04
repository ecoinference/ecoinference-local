import Foundation

/// Model download URLs. Model files are served publicly through the
/// Cloudflare-fronted CDN (docs/INFRASTRUCTURE.md) — the same direct pattern
/// as desktop's b2Service.ts, so downloads need no account and no network call
/// to build the URL. This replaced the presigned-URL Firebase Function
/// (`getModelDownloadUrl`), which required sign-in; the Function stays deployed
/// but mobile no longer calls it. Mirrors Android B2Service.kt.
final class B2Service {

    static let shared = B2Service()
    private init() {}

    static let cdnBase = "https://cdn.ecoinference.ai/file/ecoinference-models"

    /// Public CDN URL for the given model file. The model id/filename come from
    /// the same Remote Config `available_models` list the Function used to
    /// check against, so there is no allowlist step to lose.
    func modelDownloadUrl(modelId: String, filename: String) -> URL {
        URL(string: "\(Self.cdnBase)/models/\(modelId)/\(filename)")!
    }
}
