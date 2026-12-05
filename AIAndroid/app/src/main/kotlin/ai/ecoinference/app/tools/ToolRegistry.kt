package ai.ecoinference.app.tools

/**
 * Central registry for agentic tools.
 * Mirrors iOS ToolRegistry.swift.
 */
object ToolRegistry {

    private val tools = mutableMapOf<String, ToolDefinition>()

    fun register(tool: ToolDefinition) { tools[tool.name] = tool }

    /** Names small models use for run_python. Mirrors iOS ToolRegistry.aliases. */
    private val aliases = mapOf("run_python_code" to "run_python", "python" to "run_python",
        "run_code" to "run_python", "execute_python" to "run_python")

    fun find(name: String): ToolDefinition? = tools[name] ?: aliases[name]?.let { tools[it] }

    fun all(): List<ToolDefinition> = tools.values.toList()

    /**
     * Builds the system-prompt block that tells the model which tools are
     * available and how to call them.
     */
    fun systemPromptBlock(): String {
        if (tools.isEmpty()) return ""
        // Kept short on purpose: this block sits in the model's context for the
        // whole chat; at ~8,300 chars it took over half of E2B's 4,096 tokens on
        // the iPhone (2026-12-05). One line per tool; the example args show the
        // parameter names. Mirrors iOS buildSystemPromptBlock — keep the text identical.
        return buildString {
            appendLine("You can call tools on this phone. Answer general-knowledge questions (facts, definitions, history, geography, science, advice) yourself, with no tool — e.g. \"What is the capital of France?\" → \"Paris\".")
            appendLine("Call a tool only for live data from this phone (location, battery, sun or moon times here), a phone action (map, SMS, torch, SOS), or exact computation, statistics or a chart.")
            appendLine("To call one, reply with only this line — the <tool_call> tags and valid JSON, never call:NAME{...} — then wait for the result:")
            appendLine("<tool_call>{\"name\":\"TOOL_NAME\",\"args\":{...}}</tool_call>")
            appendLine("At most $MAX_TOOL_ITERATIONS tool calls per answer.")
            append("Tools (name — use — example args):")
            for (t in tools.values) append("\n• ${t.name} — ${t.description} args: ${t.argsExample}")
        }
    }
}
