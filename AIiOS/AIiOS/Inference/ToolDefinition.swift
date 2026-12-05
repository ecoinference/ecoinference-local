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

    func find(_ name: String) -> ToolDefinition? {
        tools.first { $0.name == name }
    }

    // ── System-prompt block ───────────────────────────────────────────────────

    /// Returns the block injected at the start of every system prompt so the
    /// LLM knows which tools are available and how to call them.
    func buildSystemPromptBlock() -> String {
        guard !tools.isEmpty else { return "" }

        var buf = """
You have access to device hardware tools.
Answer general-knowledge questions (facts, definitions, history, geography, science, explanations, \
everyday advice) directly from your own knowledge — do NOT call a tool for them. \
Example: "What is the capital of France?" → answer "Paris" with no tool call.
Only call a tool when the request needs something you cannot know yourself: live data from this \
device (location, battery, sun or moon times here), an action on the phone (map, SMS, torch, SOS), \
or exact computation, statistics or a chart.
When you need to use a tool, output EXACTLY one line in this format and nothing else — then wait for the result before continuing:
<tool_call>{"name":"TOOL_NAME","args":{...}}</tool_call>
IMPORTANT: The entire tool_call must be valid JSON on a single line. \
Do NOT use actual newlines inside the tool_call tags.
You have a budget of \(AgentLoop.maxIterations) tool calls for this response — plan accordingly \
and give your best answer once you've gathered what you need, rather than calling tools repeatedly.

Available tools:
"""
        for t in tools {
            buf += "\n• \(t.name)(\(t.parametersDoc)): \(t.description)"
            buf += "\n  e.g. <tool_call>{\"name\":\"\(t.name)\",\"args\":\(t.argsExample)}</tool_call>"
        }
        return buf
    }
}
