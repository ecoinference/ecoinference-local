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
                return await PythonRunner.execute(code: code)
            }
        ))
    }
}
