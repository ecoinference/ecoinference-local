package ai.ecoinference.app.tools

import android.util.Base64

/**
 * Registers the `edit_image` agentic tool.
 *
 * Uses Pillow (bundled via Chaquopy) to edit the most recently user-attached
 * image.  The image is stored in [ImageStore] by ChatScreen when the user
 * picks a photo, and is passed to Python as `img` (PIL.Image.Image).
 * The model writes Pillow code that edits `img` and assigns the result to
 * `result_img`.  The edited image is returned as a PNG.
 *
 * Call [register] once from [ai.ecoinference.app.EcoInferenceApp.onCreate].
 */
object ImageEditTools {

    fun register() {
        ToolRegistry.register(ToolDefinition(
            name = "edit_image",
            description   = "Edit the attached photo with Pillow: code changes img and must set result_img. Use ImageEnhance.Contrast(img).enhance(1.5) style calls; there is no img.enhance().",
            parametersDoc = "code",
            argsExample   = """{"code":"result_img = img.rotate(90, expand=True)"}""",
            execute = { args ->
                val code = extractCode(args)
                    ?: return@ToolDefinition ToolResult.Text("""{"error":"'code' parameter is required"}""")
                val imageBytes = ImageStore.currentImageBytes
                    ?: return@ToolDefinition ToolResult.Text(
                        """{"error":"No image attached. Please attach an image before asking me to edit it."}"""
                    )
                val imageB64 = Base64.encodeToString(imageBytes, Base64.DEFAULT)
                withHints(PythonRunner.executeImageEdit(imageB64, code))
            }
        ))
    }

    /**
     * Pillow recipes, sent only when an edit fails — they used to sit in the
     * tool's description, ~2,000 chars of every chat's context (2026-12-05).
     * No double quotes or backslashes: it is spliced into JSON as is.
     * Mirrors iOS ImageEditTools.pillowHints.
     */
    internal const val PILLOW_HINTS = "img is the photo (a PIL Image); set result_img. Pre-imported: Image, ImageEnhance, ImageFilter, ImageOps, ImageDraw. Rotate: img.rotate(90, expand=True). Flip: ImageOps.mirror(img) or ImageOps.flip(img). Grayscale: img.convert('L'). Resize: img.resize((w, h)). Crop: w,h=img.size; img.crop((w//4,h//4,3*w//4,3*h//4)). Brightness, contrast, sharpness, color: ImageEnhance.Contrast(img).enhance(1.5) (there is no img.enhance()). Blur: img.filter(ImageFilter.GaussianBlur(3)). Edges: img.filter(ImageFilter.FIND_EDGES)."

    /** Adds [PILLOW_HINTS] to an error result so the model can fix its code. */
    internal fun withHints(result: ToolResult): ToolResult {
        val t = (result as? ToolResult.Text)?.text ?: return result
        if (!t.startsWith("{") || !t.endsWith("}") || !t.contains("\"error\"")) return result
        return ToolResult.Text(t.dropLast(1) + ",\"hint\":\"" + PILLOW_HINTS + "\"}")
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
