package ai.ecoinference.app.tools

/**
 * Registers the run_python tool.
 *
 * Executes arbitrary Python 3.11 code on-device via Chaquopy (native CPython).
 * No CDN, no WebView, no network required — packages are bundled in the APK.
 *
 * Supported libraries: numpy, pandas, scipy, matplotlib, plotly, astral,
 *                      folium, shapely.
 *
 * Results:
 *   - Plain text  — print() output or result= assignment
 *   - PNG image   — matplotlib figures (auto-captured)
 *   - HTML        — plotly / folium interactive charts
 */
object PythonTools {

    fun register() {
        ToolRegistry.register(ToolDefinition(
            name          = "run_python",
            description   = "Run Python with numpy, pandas, matplotlib, sympy, requests, Pillow; print() or set result. A matplotlib figure comes back as an image.",
            parametersDoc = "code",
            argsExample   = """{"code":"print(2**10)"}""",
            execute       = { args ->
                val code = extractCode(args)
                    ?: return@ToolDefinition ToolResult.Text("""{"error":"'code' parameter missing"}""")
                withRetryHint(PythonRunner.execute(code))
            }
        ))
    }

    /**
     * After a Python error E2B tended to apologise and guess the answer (a wrong
     * standard deviation on the Xiaomi). No double quotes or backslashes: spliced
     * into JSON as is. Mirrors iOS PythonTools.retryHint.
     */
    internal const val RETRY_HINT = "Fix the code and call run_python again. Do not guess the result without running it."

    internal fun withRetryHint(result: ToolResult): ToolResult {
        val t = (result as? ToolResult.Text)?.text ?: return result
        if (!t.startsWith("{") || !t.endsWith("}") || !t.contains("\"error\"")) return result
        return ToolResult.Text(t.dropLast(1) + ",\"hint\":\"" + RETRY_HINT + "\"}")
    }

    /** The "code" string, JSON escapes undone in one pass (a Python "\\n" literal stays). */
    internal fun extractCode(args: String): String? =
        runCatching {
            (kotlinx.serialization.json.Json.parseToJsonElement(args) as kotlinx.serialization.json.JsonObject)["code"]
                ?.let { (it as kotlinx.serialization.json.JsonPrimitive).content }
        }.getOrNull()?.takeIf { it.isNotEmpty() } ?: looseExtract(args)

    /** For args that are not valid JSON: escapes undone left to right, so "\\\\n" stays "\\n". */
    private fun looseExtract(args: String): String? {
        val raw = Regex(""""code"\s*:\s*"((?:[^"\\]|\\.)*)"""", RegexOption.DOT_MATCHES_ALL)
            .find(args)?.groupValues?.get(1) ?: return null
        return Regex("""\\(.)""").replace(raw) { m ->
            when (val c = m.groupValues[1]) { "n" -> "\n"; "t" -> "\t"; else -> c }
        }.takeIf { it.isNotEmpty() }
    }
}
