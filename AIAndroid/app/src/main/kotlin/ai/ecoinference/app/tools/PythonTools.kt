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
                PythonRunner.execute(code)
            }
        ))
    }

    private fun extractCode(args: String): String? {
        val match = Regex(""""code"\s*:\s*"((?:[^"\\]|\\.)*)"""", RegexOption.DOT_MATCHES_ALL)
            .find(args) ?: return null
        return match.groupValues[1]
            .replace("\\n", "\n")
            .replace("\\t", "\t")
            .replace("\\\"", "\"")
            .replace("\\\\", "\\")
    }
}
