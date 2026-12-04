package ai.ecoinference.app.services

import java.net.URL

/**
 * Model download URLs. Model files are served publicly through the
 * Cloudflare-fronted CDN (docs/INFRASTRUCTURE.md) — the same direct pattern as
 * desktop's b2Service.ts, so downloads need no account and no network call to
 * build the URL. This replaced the presigned-URL Firebase Function
 * (`getModelDownloadUrl`), which required sign-in; the Function stays deployed
 * but mobile no longer calls it. Mirrors iOS B2Service.swift.
 */
object B2Service {

    const val CDN_BASE = "https://cdn.ecoinference.ai/file/ecoinference-models"

    /** Public CDN URL for the given model file. The model id/filename come from
     *  the same Remote Config `available_models` list the Function used to check
     *  against, so there is no allowlist step to lose. */
    fun modelDownloadUrl(modelId: String, filename: String): URL =
        URL("$CDN_BASE/models/$modelId/$filename")
}
