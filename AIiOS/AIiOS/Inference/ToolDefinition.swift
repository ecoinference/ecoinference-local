import Foundation

// MARK: - ToolDefinition

/// Describes a single agentic tool: how the LLM calls it and how the app
/// executes it. Mirrors Flutter's ToolDefinition class.
struct ToolDefinition {
    /// Short snake_case identifier used in <tool_call> JSON.
    let name:            String
    /// One-line description shown to the LLM in the system prompt.
    let description:     String
    /// Human-readable parameter list, e.g. "(no parameters)".
    let parametersDoc:   String
    /// Example args JSON for the system prompt, e.g. "{}".
    let argsExample:     String
    /// For tools that hand off to another app (Maps, Messages): the reply to
    /// show when the tool succeeds, instead of asking the model again. That
    /// follow-up call runs while this app is in the background behind the
    /// other app — on the iPhone (2026-12-04) it took 82 s after show_map and
    /// the model looped ("and the and the…").
    var replyWhenDone:   String? = nil
    /// The app-side function that performs the action and returns a ToolResult.
    /// .text  → JSON/string the model reads.
    /// .image → PNG chart for the UI; caption goes to the model.
    let execute:         ([String: Any]) async -> ToolResult
}

// MARK: - Time limit

extension ToolDefinition {

    /// Upper bound on one tool call. Long enough to answer a permission prompt
    /// or run a Python chart; short enough that a stuck tool (2026-12-03: a
    /// location tool waiting on a never-answered permission prompt froze the
    /// chat) turns into an error the model can explain instead of a hang.
    static let timeoutSeconds: Double = 45

    /// Runs the tool, but returns a timeout error after `timeoutSeconds` even if
    /// the tool never finishes. Deliberately NOT a task group: a group waits for
    /// every child, so a tool that ignores cancellation (a pending
    /// CheckedContinuation) would still block it.
    func executeWithTimeout(_ args: [String: Any],
                            timeoutSeconds: Double = ToolDefinition.timeoutSeconds) async -> ToolResult {
        let gate = ResumeOnce()
        let name = self.name
        let run  = self.execute
        return await withCheckedContinuation { (cont: CheckedContinuation<ToolResult, Never>) in
            let work = Task {
                let result = await run(args)
                if gate.claim() { cont.resume(returning: result) }
            }
            Task {
                try? await Task.sleep(nanoseconds: UInt64(timeoutSeconds * 1_000_000_000))
                guard gate.claim() else { return }
                work.cancel()
                dlog("tool \(name) timed out after \(Int(timeoutSeconds))s")
                cont.resume(returning: .text(
                    #"{"error":"The \#(name) tool didn't finish within \#(Int(timeoutSeconds)) seconds and was stopped. If a permission prompt is showing, answer it and ask again."}"#
                ))
            }
        }
    }
}

/// Lets exactly one of several racers resume a continuation.
private final class ResumeOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var done = false
    func claim() -> Bool {
        lock.lock(); defer { lock.unlock() }
        if done { return false }
        done = true
        return true
    }
}

// MARK: - ToolRegistry

/// Central catalog of all registered agentic tools.
/// Provides the system-prompt block that tells the LLM what tools it has.
final class ToolRegistry {

    static let shared = ToolRegistry()
    private init() {}

    private var tools: [ToolDefinition] = []

    // ── Registration ──────────────────────────────────────────────────────────

    /// Registers a tool. If a tool with the same name already exists it is
    /// replaced, so calling this from an init method is idempotent.
    func register(_ tool: ToolDefinition) {
        if let idx = tools.firstIndex(where: { $0.name == tool.name }) {
            tools[idx] = tool
        } else {
            tools.append(tool)
        }
    }

    var all:        [ToolDefinition] { tools }
    var hasTools:   Bool             { !tools.isEmpty }

    /// Names small models use for run_python. Mirrors Android ToolRegistry.aliases.
    static let aliases = ["run_python_code": "run_python", "python": "run_python",
                          "run_code": "run_python", "execute_python": "run_python"]

    func find(_ name: String) -> ToolDefinition? {
        let target = Self.aliases[name] ?? name
        return tools.first { $0.name == name } ?? tools.first { $0.name == target }
    }

    // ── System-prompt block ───────────────────────────────────────────────────

    /// Returns the block injected at the start of every system prompt so the
    /// LLM knows which tools are available and how to call them.
    func buildSystemPromptBlock() -> String {
        guard !tools.isEmpty else { return "" }

        // Kept short on purpose: this block sits in the model's context for the
        // whole chat. At ~8,300 chars it took over half of E2B's 4,096 tokens
        // (iPhone, 2026-12-05) and the chat memory filled every 2–3 tool turns.
        // One line per tool; the example args show the parameter names.
        // Mirrors Android ToolRegistry.systemPromptBlock — keep the text identical.
        var buf = """
You can call tools on this phone. Answer general-knowledge questions (facts, definitions, history, geography, science, advice) yourself, with no tool — e.g. "What is the capital of France?" → "Paris".
Call a tool only for live data from this phone (location, battery, sun or moon times here), a phone action (map, SMS, torch, SOS), or exact computation, statistics or a chart.
To call one, reply with only this line — the <tool_call> tags and valid JSON, never call:NAME{...} — then wait for the result:
<tool_call>{"name":"TOOL_NAME","args":{...}}</tool_call>
At most \(AgentLoop.maxIterations) tool calls per answer.
Tools (name — use — example args):
"""
        for t in tools {
            buf += "\n• \(t.name) — \(t.description) args: \(t.argsExample)"
        }
        return buf
    }
}
