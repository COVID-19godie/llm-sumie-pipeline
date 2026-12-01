#!/usr/bin/env python3
"""Headless Chrome WebGL Sumi-e Ink Baker (SVG/Image -> Ink-Wash PNG).

Zero external Python dependencies (uses stdlib + local Chrome/Chromium).

Usage:
    python3 tools/bake_ink.py
    python3 tools/bake_ink.py --input examples/svg --output examples/baked_png --size 512
    python3 tools/bake_ink.py --palette jade --open   # open in visible Chrome
"""

from __future__ import annotations

import argparse
import base64
import http.server
import json
import mimetypes
import shutil
import subprocess
import sys
import tempfile
import threading
import time
import urllib.parse
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

CHROME_PATHS = [
    "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
    "/Applications/Chromium.app/Contents/MacOS/Chromium",
    shutil.which("google-chrome") or "",
    shutil.which("chromium") or "",
    shutil.which("chromium-browser") or "",
]

BAKER_HTML = r"""<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8" />
<title>WebGL Sumi-e Ink Baker</title>
<style>
  body { background: #1e1c1a; color: #ece6d8; font-family: monospace; padding: 16px; }
  .grid { display: flex; flex-wrap: wrap; gap: 12px; margin-top: 12px; }
  .card { background: #2a2724; padding: 8px; border-radius: 6px; text-align: center; }
  canvas, img { background: repeating-conic-gradient(#333 0% 25%, #262626 0% 50%) 50% / 16px 16px; }
</style>
</head>
<body>
<div id="status">Initializing WebGL Sumi-e Baker...</div>
<div class="grid" id="grid"></div>
<script>
const VS_SRC = `
attribute vec2 a_pos;
attribute vec2 a_uv;
varying vec2 v_uv;
void main() {
  v_uv = a_uv;
  gl_Position = vec4(a_pos, 0.0, 1.0);
}`;

const FS_SRC = `
precision mediump float;
uniform sampler2D u_tex;
uniform vec2 u_texel;
uniform float u_palette; // 0.0 = cinnabar (warm/evil), 1.0 = jade+gold (cool/auspicious)
varying vec2 v_uv;

float hash(vec2 p) {
  return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float noise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  float a = hash(i);
  float b = hash(i + vec2(1.0, 0.0));
  float c = hash(i + vec2(0.0, 1.0));
  float d = hash(i + vec2(1.0, 1.0));
  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float luma(vec3 c) {
  return dot(c, vec3(0.299, 0.587, 0.114));
}

void main() {
  vec4 src = texture2D(u_tex, v_uv);
  if (src.a < 0.03) {
    gl_FragColor = vec4(0.0);
    return;
  }

  // 1. Sobel luminance edge + alpha silhouette outline for flying-white brush strokes
  vec4 tl = texture2D(u_tex, v_uv + vec2(-u_texel.x, -u_texel.y));
  vec4 tc = texture2D(u_tex, v_uv + vec2(0.0, -u_texel.y));
  vec4 tr = texture2D(u_tex, v_uv + vec2(u_texel.x, -u_texel.y));
  vec4 ml = texture2D(u_tex, v_uv + vec2(-u_texel.x, 0.0));
  vec4 mr = texture2D(u_tex, v_uv + vec2(u_texel.x, 0.0));
  vec4 bl = texture2D(u_tex, v_uv + vec2(-u_texel.x, u_texel.y));
  vec4 bc = texture2D(u_tex, v_uv + vec2(0.0, u_texel.y));
  vec4 br = texture2D(u_tex, v_uv + vec2(u_texel.x, u_texel.y));

  float gx = -luma(tl.rgb)*tl.a - 2.0*luma(ml.rgb)*ml.a - luma(bl.rgb)*bl.a
             + luma(tr.rgb)*tr.a + 2.0*luma(mr.rgb)*mr.a + luma(br.rgb)*br.a;
  float gy = -luma(tl.rgb)*tl.a - 2.0*luma(tc.rgb)*tc.a - luma(tr.rgb)*tr.a
             + luma(bl.rgb)*bl.a + 2.0*luma(bc.rgb)*bc.a + luma(br.rgb)*br.a;
  float edge = clamp(length(vec2(gx, gy)) * 1.65, 0.0, 1.0);

  float agx = -tl.a - 2.0*ml.a - bl.a + tr.a + 2.0*mr.a + br.a;
  float agy = -tl.a - 2.0*tc.a - tr.a + bl.a + 2.0*bc.a + br.a;
  float sil = clamp(length(vec2(agx, agy)) * 0.9, 0.0, 1.0);

  // 2. Xuan paper fiber grain + directional dry-brush modulation
  float grain = noise(v_uv * 96.0) * 0.65 + noise(v_uv * 240.0) * 0.35;
  float brush = noise(v_uv * vec2(42.0, 128.0));
  float stroke = clamp(max(edge, sil) * (0.78 + 0.42 * brush), 0.0, 1.0);

  // 3. Four-stage Sumi-e tonal remapping (焦墨 / 浓墨 / 淡墨 / 宣纸留白)
  float y = clamp(luma(src.rgb) + (grain - 0.5) * 0.09, 0.0, 1.0);
  vec3 c_jiao = vec3(0.095, 0.088, 0.080); // Charred ink (焦墨)
  vec3 c_nong = vec3(0.200, 0.185, 0.168); // Heavy ink (浓墨)
  vec3 c_dan  = vec3(0.490, 0.460, 0.415); // Light ink (淡墨)
  vec3 c_zhi  = vec3(0.915, 0.890, 0.825); // Xuan paper white (留白)

  vec3 ink;
  if (y < 0.28) {
    ink = mix(c_jiao, c_nong, y / 0.28);
  } else if (y < 0.62) {
    ink = mix(c_nong, c_dan, (y - 0.28) / 0.34);
  } else {
    ink = mix(c_dan, c_zhi, (y - 0.62) / 0.38);
  }

  // 4. Traditional mineral pigment accent on chromatic SVG regions
  float sat = max(src.r, max(src.g, src.b)) - min(src.r, min(src.g, src.b));
  if (u_palette < 0.5) {
    // Cinnabar (朱砂)
    vec3 zhu = vec3(0.62, 0.19, 0.14);
    float red_bias = clamp((src.r - src.b) * 1.4 + sat * 0.55, 0.0, 1.0);
    ink = mix(ink, zhu, red_bias * 0.58 * (1.0 - stroke * 0.6));
  } else {
    // Jade & Gold (青玉 / 鎏金)
    vec3 jade = vec3(0.24, 0.50, 0.38);
    vec3 gold = vec3(0.76, 0.58, 0.24);
    vec3 accent = (src.r > src.g && src.r > src.b) ? gold : jade;
    ink = mix(ink, accent, clamp(sat * 1.35 + 0.12, 0.0, 0.72) * (1.0 - stroke * 0.5));
  }

  // 5. Crisp charred-ink outline
  ink = mix(ink, c_jiao, stroke * 0.88);
  float out_a = clamp(src.a + sil * 0.35, 0.0, 1.0);
  gl_FragColor = vec4(ink, out_a);
}`;

function compileShader(gl, type, src) {
  const sh = gl.createShader(type);
  gl.shaderSource(sh, src);
  gl.compileShader(sh);
  if (!gl.getShaderParameter(sh, gl.COMPILE_STATUS)) {
    throw new Error(gl.getShaderInfoLog(sh));
  }
  return sh;
}

function loadImage(url) {
  return new Promise((resolve, reject) => {
    const img = new Image();
    img.crossOrigin = "anonymous";
    img.onload = () => resolve(img);
    img.onerror = () => reject(new Error("Failed to load " + url));
    img.src = url;
  });
}

async function run() {
  const statusEl = document.getElementById("status");
  const gridEl = document.getElementById("grid");
  const manifest = await (await fetch("/manifest.json")).json();

  const glCanvas = document.createElement("canvas");
  const gl = glCanvas.getContext("webgl", { alpha: true, premultipliedAlpha: false, preserveDrawingBuffer: true });
  if (!gl) {
    await fetch("/done?ok=0&err=" + encodeURIComponent("WebGL unavailable"), { method: "POST" });
    statusEl.textContent = "ERROR: WebGL unavailable";
    return;
  }

  const prog = gl.createProgram();
  gl.attachShader(prog, compileShader(gl, gl.VERTEX_SHADER, VS_SRC));
  gl.attachShader(prog, compileShader(gl, gl.FRAGMENT_SHADER, FS_SRC));
  gl.linkProgram(prog);
  gl.useProgram(prog);

  const buf = gl.createBuffer();
  gl.bindBuffer(gl.ARRAY_BUFFER, buf);
  gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([
    -1, -1, 0, 1,
     1, -1, 1, 1,
    -1,  1, 0, 0,
     1,  1, 1, 0,
  ]), gl.STATIC_DRAW);

  const aPos = gl.getAttribLocation(prog, "a_pos");
  const aUv = gl.getAttribLocation(prog, "a_uv");
  gl.enableVertexAttribArray(aPos);
  gl.enableVertexAttribArray(aUv);
  gl.vertexAttribPointer(aPos, 2, gl.FLOAT, false, 16, 0);
  gl.vertexAttribPointer(aUv, 2, gl.FLOAT, false, 16, 8);

  const uTex = gl.getUniformLocation(prog, "u_tex");
  const uTexel = gl.getUniformLocation(prog, "u_texel");
  const uPalette = gl.getUniformLocation(prog, "u_palette");

  const srcCanvas = document.createElement("canvas");
  const srcCtx = srcCanvas.getContext("2d");

  let baked = 0;
  for (const item of manifest) {
    statusEl.textContent = `Baking ${baked + 1}/${manifest.length}: ${item.id} (${item.size}x${item.size})`;
    const img = await loadImage(item.url);
    const S = item.size;
    srcCanvas.width = S;
    srcCanvas.height = S;
    srcCtx.clearRect(0, 0, S, S);

    const pad = Math.round(S * 0.04);
    const maxW = S - pad * 2;
    const scale = Math.min(maxW / img.width, maxW / img.height);
    const dw = img.width * scale;
    const dh = img.height * scale;
    srcCtx.drawImage(img, (S - dw) * 0.5, S - pad - dh, dw, dh);

    glCanvas.width = S;
    glCanvas.height = S;
    gl.viewport(0, 0, S, S);
    gl.clearColor(0, 0, 0, 0);
    gl.clear(gl.COLOR_BUFFER_BIT);

    const tex = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D, tex);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, srcCanvas);

    gl.uniform1i(uTex, 0);
    gl.uniform2f(uTexel, 1.0 / S, 1.0 / S);
    gl.uniform1f(uPalette, item.palette === "jade" ? 1.0 : 0.0);
    gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
    gl.deleteTexture(tex);

    const dataUrl = glCanvas.toDataURL("image/png");
    await fetch("/save?name=" + encodeURIComponent(item.id + ".png"), {
      method: "POST",
      headers: { "Content-Type": "text/plain" },
      body: dataUrl,
    });

    const card = document.createElement("div");
    card.className = "card";
    const preview = document.createElement("img");
    preview.src = dataUrl;
    preview.width = 128;
    preview.height = 128;
    const cap = document.createElement("div");
    cap.textContent = item.id;
    card.appendChild(preview);
    card.appendChild(cap);
    gridEl.appendChild(card);

    baked++;
  }

  statusEl.textContent = `DONE: Baked ${baked} assets.`;
  await fetch(`/done?ok=1&count=${baked}`, { method: "POST" });
}

run().catch(async (err) => {
  document.getElementById("status").textContent = "ERROR: " + err.message;
  await fetch("/done?ok=0&err=" + encodeURIComponent(err.message), { method: "POST" });
});
</script>
</body>
</html>
"""


def find_chrome() -> str:
    for p in CHROME_PATHS:
        if p and Path(p).exists():
            return p
    raise FileNotFoundError("Chrome/Chromium not found. Install Chrome or add it to PATH.")


def collect_manifest(in_dir: Path, size: int, palette: str) -> tuple[list[dict], dict[str, Path]]:
    items: list[dict] = []
    files: dict[str, Path] = {}
    for f in sorted(in_dir.iterdir()):
        if f.suffix.lower() not in {".svg", ".png", ".webp", ".jpg", ".jpeg"}:
            continue
        pal = palette
        if pal == "auto":
            pal = "jade" if f.stem.startswith(("good_", "jade_")) else "cinnabar"
        files[f.name] = f
        items.append({
            "id": f.stem,
            "url": f"/src/{urllib.parse.quote(f.name)}",
            "size": size,
            "palette": pal,
        })
    return items, files


def main() -> int:
    parser = argparse.ArgumentParser(description="Bake SVG/image assets into Sumi-e ink-wash PNGs via Headless WebGL.")
    parser.add_argument("--input", type=Path, default=ROOT / "examples" / "svg", help="Input directory of SVG/PNG files")
    parser.add_argument("--output", type=Path, default=ROOT / "examples" / "baked_png", help="Output directory for PNGs")
    parser.add_argument("--size", type=int, default=512, help="Output square resolution in pixels (default: 512)")
    parser.add_argument("--palette", choices=["auto", "cinnabar", "jade"], default="auto", help="Accent pigment palette")
    parser.add_argument("--open", action="store_true", help="Open visible Chrome preview instead of headless mode")
    args = parser.parse_args()

    in_dir: Path = args.input.resolve()
    out_dir: Path = args.output.resolve()
    out_dir.mkdir(parents=True, exist_ok=True)

    manifest, file_map = collect_manifest(in_dir, args.size, args.palette)
    if not manifest:
        print(f"No supported files found in {in_dir}")
        return 1

    done_event = threading.Event()
    result_info = {"ok": False, "count": 0, "err": ""}

    class BakerHandler(http.server.BaseHTTPRequestHandler):
        def log_message(self, fmt: str, *args) -> None:
            pass

        def do_GET(self) -> None:
            parsed = urllib.parse.urlparse(self.path)
            if parsed.path == "/":
                body = BAKER_HTML.encode("utf-8")
                self.send_response(200)
                self.send_header("Content-Type", "text/html; charset=utf-8")
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)
                return
            if parsed.path == "/manifest.json":
                body = json.dumps(manifest).encode("utf-8")
                self.send_response(200)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)
                return
            if parsed.path.startswith("/src/"):
                key = urllib.parse.unquote(parsed.path[len("/src/"):])
                fpath = file_map.get(key)
                if fpath is None or not fpath.exists():
                    self.send_error(404)
                    return
                mime, _ = mimetypes.guess_type(str(fpath))
                if fpath.suffix.lower() == ".svg":
                    mime = "image/svg+xml"
                body = fpath.read_bytes()
                self.send_response(200)
                self.send_header("Content-Type", mime or "application/octet-stream")
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)
                return
            self.send_error(404)

        def do_POST(self) -> None:
            parsed = urllib.parse.urlparse(self.path)
            qs = urllib.parse.parse_qs(parsed.query)
            length = int(self.headers.get("Content-Length", "0"))
            raw_body = self.rfile.read(length) if length > 0 else b""

            if parsed.path == "/save":
                name = Path(qs.get("name", ["out.png"])[0]).name
                text = raw_body.decode("utf-8")
                if "," in text:
                    text = text.split(",", 1)[1]
                (out_dir / name).write_bytes(base64.b64decode(text))
                self.send_response(200)
                self.end_headers()
                self.wfile.write(b"OK")
                return

            if parsed.path == "/done":
                result_info["ok"] = qs.get("ok", ["0"])[0] == "1"
                result_info["count"] = int(qs.get("count", ["0"])[0])
                result_info["err"] = qs.get("err", [""])[0]
                self.send_response(200)
                self.end_headers()
                self.wfile.write(b"OK")
                done_event.set()
                return

            self.send_error(404)

    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), BakerHandler)
    port = server.server_address[1]
    threading.Thread(target=server.serve_forever, daemon=True).start()

    chrome_bin = find_chrome()
    url = f"http://127.0.0.1:{port}/"
    proc = None
    try:
        with tempfile.TemporaryDirectory(prefix="ink_baker_") as prof_dir:
            cmd = [
                chrome_bin,
                f"--user-data-dir={prof_dir}",
                "--no-first-run",
                "--no-default-browser-check",
                "--enable-webgl",
                "--use-gl=angle",
                "--use-angle=swiftshader",
                "--ignore-gpu-blocklist",
            ]
            if not args.open:
                cmd.append("--headless=new")
            cmd.append(url)
            proc = subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

            if not done_event.wait(timeout=90.0):
                print("ERROR: Chrome WebGL bake timed out after 90s", file=sys.stderr)
                return 1
            if not result_info["ok"]:
                print(f"ERROR: WebGL bake failed: {result_info['err']}", file=sys.stderr)
                return 1
            if args.open:
                print(f"Preview open at {url} (Ctrl+C to close)")
                while proc.poll() is None:
                    time.sleep(0.5)
            print(f"Baked {result_info['count']} asset(s) -> {out_dir}")
            return 0
    finally:
        if proc is not None and proc.poll() is None and not args.open:
            proc.terminate()
            try:
                proc.wait(timeout=5)
            except subprocess.TimeoutExpired:
                proc.kill()
        server.shutdown()


if __name__ == "__main__":
    raise SystemExit(main())
