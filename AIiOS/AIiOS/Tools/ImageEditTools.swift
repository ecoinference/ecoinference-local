import Foundation

/// Registers the `edit_image` agentic tool.
///
/// The tool uses the Pillow library to edit the most recently user-attached
/// image.  The image is stored in `ImageStore.shared` by ChatView when the
/// user picks a photo, and is passed to Python as `img` (PIL.Image.Image).
/// The model writes Pillow code that edits `img` and assigns the result to
/// `result_img`.  The edited image is returned as a PNG.
///
/// Call `ImageEditTools.register()` once from `AIiOSApp.registerTools()`.
enum ImageEditTools {

    static func register() {
        ToolRegistry.shared.register(ToolDefinition(
            name: "edit_image",
            description:   "Edit the attached photo with Pillow: code changes img and must set result_img. Use ImageEnhance.Contrast(img).enhance(1.5) style calls; there is no img.enhance().",
            parametersDoc: "code",
            argsExample:   #"{"code":"result_img = img.rotate(90, expand=True)"}"#,
            execute: { args in
                guard let code = args["code"] as? String, !code.isEmpty else {
                    return .text(#"{"error":"'code' parameter is required"}"#)
                }
                guard let imageData = ImageStore.shared.currentImageData else {
                    return .text(#"{"error":"No image attached. Please attach an image before asking me to edit it."}"#)
                }
                let imageB64 = imageData.base64EncodedString()
                return withHints(await PythonRunner.executeImageEdit(imageB64: imageB64, code: code))
            }
        ))
    }

    /// Pillow recipes, sent only when an edit fails — they used to sit in the
    /// tool's description, ~2,000 chars of every chat's context (2026-12-05).
    /// No double quotes or backslashes: it is spliced into JSON as is.
    static let pillowHints = "img is the photo (a PIL Image); set result_img. Pre-imported: Image, ImageEnhance, ImageFilter, ImageOps, ImageDraw. Rotate: img.rotate(90, expand=True). Flip: ImageOps.mirror(img) or ImageOps.flip(img). Grayscale: img.convert('L'). Resize: img.resize((w, h)). Crop: w,h=img.size; img.crop((w//4,h//4,3*w//4,3*h//4)). Brightness, contrast, sharpness, color: ImageEnhance.Contrast(img).enhance(1.5) (there is no img.enhance()). Blur: img.filter(ImageFilter.GaussianBlur(3)). Edges: img.filter(ImageFilter.FIND_EDGES)."

    /// Adds `pillowHints` to an error result so the model can fix its code.
    static func withHints(_ result: ToolResult) -> ToolResult {
        guard case .text(let t) = result, t.hasPrefix("{"), t.hasSuffix("}"),
              t.contains(#""error""#) else { return result }
        return .text(String(t.dropLast()) + #","hint":""# + pillowHints + #""}"#)
    }
}
