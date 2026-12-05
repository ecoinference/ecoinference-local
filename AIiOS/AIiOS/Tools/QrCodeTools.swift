import Foundation

/// Registers the `generate_qr` agentic tool.
///
/// Generates a QR code PNG using the `qrcode` Python library (bundled in app_packages).
/// Supports any text payload: URLs, plain text, WiFi credentials, vCard contacts.
///
/// Call `QrCodeTools.register()` once from `AIiOSApp.registerTools()`.
enum QrCodeTools {

    static func register() {
        ToolRegistry.shared.register(ToolDefinition(
            name: "generate_qr",
            description:   "QR code image for text, a URL or a WiFi string (optional box_size, border).",
            parametersDoc: "text, box_size, border",
            argsExample:   #"{"text":"https://example.com"}"#,
            execute: { args in
                guard let text = args["text"] as? String, !text.isEmpty else {
                    return .text(#"{"error":"'text' parameter is required"}"#)
                }
                let boxSize = (args["box_size"] as? Int) ?? 10
                let border  = (args["border"]   as? Int) ?? 4
                return await PythonRunner.executeGenerateQr(
                    text: text, boxSize: boxSize, border: border)
            }
        ))
    }
}
