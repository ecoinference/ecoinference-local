"""
On-device Python execution module for EcoInference.

Called from Swift via PythonKit:
    let runner = Python.import("runner")
    let result = runner.run_code(code)

Returns a list [type, value] where:
    type  = "text" | "image" | "html" | "error"
    value = string (plain text / base64 PNG / full HTML / error message)
"""

import os
import sys
import io
import traceback
import base64
import webbrowser

# Force Agg (non-interactive) backend before matplotlib is imported anywhere.
os.environ["MPLBACKEND"] = "Agg"

# Prevent any plotting library from popping a browser/local server over the app.
# plotly's fig.show() defaults to the "browser" renderer in some environments,
# which starts a local HTTP server (127.0.0.1) and calls webbrowser.open() —
# on iOS that surfaces as an actual browser window opening on top of the app.
# We always want HTML returned via to_html() (see Priority 2 below), never
# shown directly, so disable browser-opening at the source — covers any
# model-generated code that calls .show() instead of leaving the figure for
# us to detect in the namespace.
webbrowser.open         = lambda *a, **k: False
webbrowser.open_new      = lambda *a, **k: False
webbrowser.open_new_tab  = lambda *a, **k: False

try:
    import plotly.io as pio  # noqa: PLC0415
    # All of plotly's built-in renderers (json, notebook, browser, …) either
    # open something or require IPython's display machinery, which raises
    # ValueError outside a notebook. fig.show() is never useful in this
    # sandboxed exec() — we always pull the figure from the namespace and
    # call to_html() ourselves (see Priority 2 below) — so make it a true no-op.
    pio.show = lambda *a, **k: None
except ImportError:
    pass


# ── Time limit ────────────────────────────────────────────────────────────────
# The app stops waiting for a tool after 45 s, but that doesn't stop Python:
# on the iPhone (2026-12-05) `while True: pass` kept a core busy after the
# tool had timed out, and the next reply took ~3x longer. Stop the code
# itself, just before the app's own limit, by raising an exception in the
# thread running it (delivered between bytecodes, so a long C call such as a
# big numpy op finishes first).
TIME_LIMIT_SECONDS = 40


class CodeTimeLimit(BaseException):
    """BaseException so user code's `except Exception:` can't swallow it."""


def _start_time_limit(seconds: float):
    """Arm the limit for the calling thread; returns a disarm() function."""
    import ctypes  # noqa: PLC0415
    import threading  # noqa: PLC0415

    target = threading.get_ident()
    lock = threading.Lock()
    state = {"armed": True}

    def fire():
        with lock:
            if state["armed"]:
                ctypes.pythonapi.PyThreadState_SetAsyncExc(
                    ctypes.c_ulong(target), ctypes.py_object(CodeTimeLimit))

    timer = threading.Timer(seconds, fire)
    timer.daemon = True
    timer.start()

    def disarm():
        with lock:
            state["armed"] = False
        timer.cancel()

    return disarm


def _exec_with_last_value(code: str, namespace: dict) -> None:
    """exec() the code; if it ends in a bare expression and sets no `result`,
    keep that expression's value as `result`, like the Python prompt does.
    The model often ends with `solve(x**2 - 5*x + 6, x)` and no print()
    (iPhone, 2026-12-05), which used to come back as "no output"."""
    import ast  # noqa: PLC0415

    tree = ast.parse(code, "<run_code>", "exec")
    last = tree.body[-1] if tree.body and isinstance(tree.body[-1], ast.Expr) else None
    if last is None:
        exec(compile(tree, "<run_code>", "exec"), namespace)  # noqa: S102
        return
    tree.body = tree.body[:-1]
    exec(compile(tree, "<run_code>", "exec"), namespace)  # noqa: S102
    value = eval(compile(ast.Expression(last.value), "<run_code>", "eval"), namespace)  # noqa: S307
    if value is not None and namespace.get("result") is None:
        namespace["result"] = value


def run_code(code: str, time_limit: float = TIME_LIMIT_SECONDS) -> list:
    """Execute code and return [type, value]."""

    # ── Capture stdout ────────────────────────────────────────────────────────
    old_stdout = sys.stdout
    sys.stdout = captured = io.StringIO()

    namespace: dict = {}

    # Start with no figures: a run that failed after plt.figure() used to leave
    # its figure open, and the next run returned that stale chart instead of
    # its own output (Xiaomi, 2026-12-05: print(math.factorial(20)) came back
    # as "Python-generated plot").
    try:
        import matplotlib.pyplot as _plt  # noqa: PLC0415
        _plt.close("all")
    except ImportError:
        pass

    try:
        disarm = _start_time_limit(time_limit)
    except Exception:  # no ctypes: run without a limit (the app's own limit still applies)
        disarm = lambda: None  # noqa: E731
    try:
        try:
            _exec_with_last_value(code, namespace)
        finally:
            disarm()
    except CodeTimeLimit:
        sys.stdout = old_stdout
        return ["error", f"The code was stopped after {time_limit:g} seconds (time limit). "
                         "Look for an endless loop, or do less work."]
    except Exception:
        sys.stdout = old_stdout
        return ["error", traceback.format_exc().strip()]
    finally:
        sys.stdout = old_stdout

    stdout_val = captured.getvalue()

    # ── Priority 1: matplotlib figure → PNG base64 ────────────────────────────
    try:
        import matplotlib.pyplot as plt  # noqa: PLC0415
        if plt.get_fignums():
            buf = io.BytesIO()
            plt.gcf().savefig(buf, format="png", bbox_inches="tight", dpi=150)
            plt.close("all")
            buf.seek(0)
            return ["image", base64.b64encode(buf.read()).decode("ascii")]
    except ImportError:
        pass

    # ── Priority 2: plotly figure in namespace → full HTML ────────────────────
    try:
        import plotly.basedatatypes as _pbt  # noqa: PLC0415
        for v in reversed(list(namespace.values())):
            if isinstance(v, _pbt.BaseFigure):
                return ["html", v.to_html(include_plotlyjs="cdn", full_html=True)]
    except ImportError:
        pass

    # ── Priority 3: explicit `result` variable ────────────────────────────────
    result = namespace.get("result")
    if result is not None:
        s = str(result).strip()
        if s.startswith("data:image/png;base64,"):
            return ["image", s.removeprefix("data:image/png;base64,")]
        if s.lstrip().startswith("<!DOCTYPE") or s.lstrip().startswith("<html"):
            return ["html", s]
        if s:
            return ["text", s]

    # ── Priority 4: stdout from print() ──────────────────────────────────────
    if stdout_val.strip():
        return ["text", stdout_val.strip()]

    # ── Nothing produced ──────────────────────────────────────────────────────
    return [
        "error",
        "Code ran but produced no output. "
        "Assign your answer to 'result' or use print().",
    ]


def generate_qr(text: str, box_size: int = 10, border: int = 4) -> list:
    """
    Generate a QR code PNG from any text, URL, or structured data.

    Returns [type, value] with type="image" and value=base64 PNG.
    The image uses EcoInference brand colors (green on dark).
    """
    import qrcode  # noqa: PLC0415
    from PIL import Image as _Image  # noqa: PLC0415

    if not text or not text.strip():
        return ["error", "text must not be empty"]

    qr = qrcode.QRCode(
        version=None,           # auto-pick smallest version that fits
        error_correction=qrcode.constants.ERROR_CORRECT_M,
        box_size=max(1, min(box_size, 20)),
        border=max(0, min(border, 10)),
    )
    qr.add_data(text)
    qr.make(fit=True)

    img = qr.make_image(fill_color="#22C55E", back_color="#0F2415")

    buf = io.BytesIO()
    img.save(buf, format="PNG")
    buf.seek(0)
    return ["image", base64.b64encode(buf.read()).decode("ascii")]


def edit_image(image_b64: str, code: str) -> list:
    """
    Edit an image using Pillow and return the result as a PNG.

    The input image is decoded from `image_b64` (base64 JPEG/PNG) and
    injected into the execution namespace as `img` (PIL.Image.Image).
    The code must assign the edited image to `result_img`.

    Returns [type, value] with the same contract as run_code().
    """
    from PIL import Image, ImageEnhance, ImageFilter, ImageOps, ImageDraw  # noqa: PLC0415

    # ── Decode input image ────────────────────────────────────────────────────
    try:
        img_bytes = base64.b64decode(image_b64)
        img = Image.open(io.BytesIO(img_bytes))
        img.load()  # force decode so errors surface here
    except Exception:
        return ["error", "Failed to decode input image:\n" + traceback.format_exc().strip()]

    # ── Build namespace with Pillow helpers pre-imported ─────────────────────
    namespace: dict = {
        "img":           img,
        "Image":         Image,
        "ImageEnhance":  ImageEnhance,
        "ImageFilter":   ImageFilter,
        "ImageOps":      ImageOps,
        "ImageDraw":     ImageDraw,
    }

    # ── Capture stdout ────────────────────────────────────────────────────────
    old_stdout = sys.stdout
    sys.stdout = io.StringIO()

    try:
        exec(compile(code, "<edit_image>", "exec"), namespace)  # noqa: S102
    except Exception:
        sys.stdout = old_stdout
        return ["error", traceback.format_exc().strip()]
    finally:
        sys.stdout = old_stdout

    # ── Extract result image ──────────────────────────────────────────────────
    # Primary: look for the canonical `result_img` variable.
    # Fallback: if the model used a different name (output, edited, new_img …)
    # accept the last PIL Image assigned in the namespace that isn't `img`.
    _injected_keys = {"img", "Image", "ImageEnhance", "ImageFilter", "ImageOps", "ImageDraw"}
    result_img = namespace.get("result_img")
    if result_img is None:
        for _key, _val in reversed(list(namespace.items())):
            if _key not in _injected_keys and isinstance(_val, Image.Image):
                result_img = _val
                break
    if result_img is None:
        return [
            "error",
            "Code must assign the edited image to `result_img`.\n"
            "Example: result_img = img.rotate(90)",
        ]
    if not isinstance(result_img, Image.Image):
        return ["error", f"`result_img` must be a PIL.Image.Image, got {type(result_img).__name__}"]

    # ── Encode result as PNG base64 ───────────────────────────────────────────
    try:
        buf = io.BytesIO()
        result_img.save(buf, format="PNG")
        buf.seek(0)
        return ["image", base64.b64encode(buf.read()).decode("ascii")]
    except Exception:
        return ["error", "Failed to encode result image:\n" + traceback.format_exc().strip()]
