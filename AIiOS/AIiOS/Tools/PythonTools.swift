import Foundation

/// Registers the `run_python` agentic tool, which executes Python code
/// on-device using the embedded BeeWare CPython runtime.
///
/// Call `PythonTools.register()` once from `AIiOSApp.registerTools()`.
enum PythonTools {

    static func register() {
        ToolRegistry.shared.register(ToolDefinition(
            name: "run_python",
            description:   "Run Python with numpy, pandas, matplotlib, sympy, requests, Pillow; print() or set result. A matplotlib figure comes back as an image.",
            parametersDoc: "code",
            argsExample:   #"{"code":"print(2**10)"}"#,
            execute: { args in
                guard let code = args["code"] as? String, !code.isEmpty else {
                    return .text(#"{"error":"'code' parameter is required"}"#)
                }
                return withRetryHint(await PythonRunner.execute(code: code))
            }
        ))
    }

    /// After a Python error E2B tended to apologise and guess the answer (a wrong
    /// standard deviation on the Xiaomi). Mirrors Android PythonTools.RETRY_HINT.
    static let retryHint = "Fix the code and call run_python again. Do not guess the result without running it."

    static func withRetryHint(_ result: ToolResult) -> ToolResult {
        guard case .text(let t) = result, t.hasPrefix("{"), t.hasSuffix("}"),
              t.contains(#""error""#) else { return result }
        return .text(String(t.dropLast()) + #","hint":""# + retryHint + #""}"#)
    }
}
