package ai.ecoinference.app.services

import ai.ecoinference.app.inference.InferenceMessage
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.Serializable
import kotlinx.serialization.decodeFromString
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import java.util.Base64
import java.util.concurrent.TimeUnit

class GeminiServiceException(message: String, val status: Int = 0) : Exception(message)

/**
 * Calls Google's Gemini API — the cloud tier of the LLM router.
 * Takes the same [InferenceMessage] shape InferenceService uses so call sites
 * can swap local/cloud without reshaping the conversation. Mirrors iOS
 * GeminiService.swift.
 */
object GeminiService {

    /** "latest" alias so we don't need to track Google's dot-version bumps. */
    const val DEFAULT_MODEL = "gemini-flash-latest"

    /** Lighter model tried when the default is overloaded (HTTP 503 "The model is
     *  overloaded", seen from the iPhone on 2026-12-06). Mirrors iOS fallbackModel. */
    const val FALLBACK_MODEL = "gemini-flash-lite-latest"

    private const val TAG = "GeminiService"

    /** Busy or overloaded answers that are worth one more try: 429, 500, 503. */
    fun isRetryable(status: Int): Boolean = status == 429 || status == 500 || status == 503

    /** The calls to make, in order, with the wait (ms) before each: the model, the
     *  same model again after 1.5 s, then the lighter model. Mirrors iOS attemptPlan. */
    fun attemptPlan(model: String): List<Pair<String, Long>> =
        listOf(model to 0L, model to 1500L) + if (model != FALLBACK_MODEL) listOf(FALLBACK_MODEL to 0L) else emptyList()

    private val client = OkHttpClient.Builder()
        .connectTimeout(60, TimeUnit.SECONDS)
        .readTimeout(60, TimeUnit.SECONDS)
        .build()

    private val json = Json { ignoreUnknownKeys = true; explicitNulls = false }

    /** Stall timeout for router-chosen cloud turns. OkHttp's read timeout is
     *  per-read (resets as bytes arrive), so this only fires when the
     *  connection goes silent. Short because the caller falls back to the
     *  on-device model. Mirrors iOS GeminiService.routedTimeoutSeconds. */
    const val ROUTED_TIMEOUT_SECONDS = 15L

    /** A few words for the "answered on-device instead" note. Mirrors iOS. */
    fun shortReason(e: Throwable): String = when {
        e is java.net.SocketTimeoutException || e is java.io.InterruptedIOException -> "timed out"
        e is java.net.UnknownHostException -> "offline"
        e is java.io.IOException -> "network error"
        e is GeminiServiceException && e.message?.startsWith("No Gemini API key") == true -> "no Gemini API key set"
        e is GeminiServiceException && e.message?.startsWith("Gemini API error") == true ->
            "HTTP " + (e.message!!.removePrefix("Gemini API error ").substringBefore(":"))
        e is GeminiServiceException && e.message?.contains("empty response") == true -> "empty response"
        e is GeminiServiceException -> "unreadable response"
        else -> "error"
    }

    /** Non-streaming chat completion against Gemini. When Google answers busy
     *  (429, 500, 503) the call is retried once, then sent to the lighter model;
     *  with [lighterOnTimeout], a timeout also moves on to the lighter model.
     *  Any other error is thrown at once. */
    suspend fun chat(
        messages: List<InferenceMessage>,
        systemPrompt: String? = null,
        apiKey: String,
        model: String = DEFAULT_MODEL,
        maxTokens: Int = 2048,
        temperature: Float = 0.8f,
        timeoutSeconds: Long = 60,
        lighterOnTimeout: Boolean = false,
    ): String {
        var lastError: Exception? = null
        var skipToLighter = false
        for ((attemptModel, delayMs) in attemptPlan(model)) {
            if (skipToLighter && attemptModel == model) continue
            if (delayMs > 0) kotlinx.coroutines.delay(delayMs)
            val started = System.nanoTime()
            try {
                val text = chatOnce(messages, systemPrompt, apiKey, attemptModel, maxTokens, temperature, timeoutSeconds)
                android.util.Log.i(TAG, "$attemptModel answered in %.1f s, ${text.length} chars".format((System.nanoTime() - started) / 1e9) +
                    if (attemptModel != model) " (after $model was busy)" else "")
                return text
            } catch (e: GeminiServiceException) {
                if (!isRetryable(e.status)) throw e
                android.util.Log.w(TAG, "$attemptModel HTTP ${e.status} — ${e.message?.take(200)}")
                lastError = e
            } catch (e: java.io.InterruptedIOException) {
                // A slow, busy model sends nothing until its whole answer is ready
                // (iPhone, 2026-12-06): go straight to the lighter one. Mirrors iOS.
                if (!lighterOnTimeout || attemptModel == FALLBACK_MODEL) throw e
                android.util.Log.w(TAG, "$attemptModel timed out after $timeoutSeconds s — trying $FALLBACK_MODEL")
                lastError = e
                skipToLighter = true
            }
        }
        throw lastError ?: GeminiServiceException("Gemini returned an empty response.")
    }

    private suspend fun chatOnce(
        messages: List<InferenceMessage>,
        systemPrompt: String?,
        apiKey: String,
        model: String,
        maxTokens: Int,
        temperature: Float,
        timeoutSeconds: Long,
    ): String = withContext(Dispatchers.IO) {
        if (apiKey.isBlank()) {
            throw GeminiServiceException("No Gemini API key set. Add one in Settings → Cloud AI.")
        }

        val body = GeminiRequest(
            contents = messages.map { it.toGeminiContent() },
            systemInstruction = systemPrompt?.takeIf { it.isNotBlank() }
                ?.let { GeminiSystemInstruction(listOf(GeminiPart(text = it))) },
            generationConfig = GeminiGenerationConfig(temperature, maxTokens),
        )
        val requestJson = json.encodeToString(body)

        val request = Request.Builder()
            .url("https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent")
            .addHeader("Content-Type", "application/json")
            // Header (not query string) keeps the key out of URLs/logs.
            .addHeader("x-goog-api-key", apiKey)
            .post(requestJson.toRequestBody("application/json".toMediaType()))
            .build()

        val callClient = if (timeoutSeconds == 60L) client else client.newBuilder()
            .connectTimeout(timeoutSeconds, TimeUnit.SECONDS)
            .readTimeout(timeoutSeconds, TimeUnit.SECONDS)
            .build()
        callClient.newCall(request).execute().use { response ->
            val responseBody = response.body?.string().orEmpty()
            if (!response.isSuccessful) {
                throw GeminiServiceException("Gemini API error ${response.code}: $responseBody", response.code)
            }
            val parsed: GeminiResponse = try {
                json.decodeFromString(responseBody)
            } catch (e: Exception) {
                throw GeminiServiceException("Failed to decode Gemini response: ${e.message}")
            }
            parsed.candidates?.firstOrNull()?.content?.parts?.firstOrNull()?.text
                ?: throw GeminiServiceException("Gemini returned an empty response.")
        }
    }
}

private fun InferenceMessage.toGeminiContent(): GeminiContent {
    // Gemini uses "model" for assistant turns, "user" for everything else.
    val role = if (this.role == "assistant") "model" else "user"
    val parts = buildList {
        if (text.isNotEmpty()) add(GeminiPart(text = text))
        imageBytes?.let {
            add(GeminiPart(inlineData = GeminiInlineData(
                mimeType = "image/jpeg",
                data     = Base64.getEncoder().encodeToString(it),
            )))
        }
    }
    return GeminiContent(role, parts)
}

// MARK: - Request models

@Serializable
private data class GeminiRequest(
    val contents: List<GeminiContent>,
    val systemInstruction: GeminiSystemInstruction? = null,
    val generationConfig: GeminiGenerationConfig,
)

@Serializable
private data class GeminiSystemInstruction(val parts: List<GeminiPart>)

@Serializable
private data class GeminiGenerationConfig(val temperature: Float, val maxOutputTokens: Int)

@Serializable
private data class GeminiContent(val role: String, val parts: List<GeminiPart>)

/** Exactly one of [text] / [inlineData] is set per part. */
@Serializable
private data class GeminiPart(
    val text: String? = null,
    val inlineData: GeminiInlineData? = null,
)

@Serializable
private data class GeminiInlineData(val mimeType: String, val data: String)

// MARK: - Response models

@Serializable
private data class GeminiResponse(val candidates: List<GeminiCandidate>? = null)

@Serializable
private data class GeminiCandidate(val content: GeminiResponseContent? = null)

@Serializable
private data class GeminiResponseContent(val parts: List<GeminiResponsePart>? = null)

@Serializable
private data class GeminiResponsePart(val text: String? = null)
