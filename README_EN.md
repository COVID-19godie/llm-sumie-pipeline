# LLM Sumi-e Pipeline | Diffusion-Free Ink-Wash Game Art Pipeline

English | [中文说明](README.md)

A **zero-diffusion, zero-VRAM** Chinese Sumi-e (ink-wash) art pipeline for 2D games:  
**LLM generates structured SVGs** → **Headless WebGL Sumi-e Shader bakes ink textures** → **Godot skeletal rig & paper-tooth shader assemble and animate parts**.

---

## Why Not Diffusion Models? (LLM + Procedural Ink vs. Diffusion)

Using Stable Diffusion / Flux / Midjourney for a Sumi-e game often leads to *"great single images, painful to ship in-game"*. This pipeline splits the responsibility: **LLMs handle geometry and semantic structure; Shaders handle ink washes, flying-white strokes, and Xuan paper texture.**

| Dimension | LLM + SVG + Procedural Shader | Diffusion Models (SD / Flux / MJ) |
| :--- | :--- | :--- |
| **Hardware & Cost** | Zero GPU/VRAM required; runs on CPU + headless browser in seconds | Requires high-VRAM GPU or paid image-gen APIs |
| **Modularity & Rigging** | Natively outputs clean vector parts (`head`, `torso`, `limbs`, `weapon`) ready for bone rigging | Flat raster images; splitting limbs requires extra segmentation & inpainting |
| **Style Consistency** | **Deterministic**: every asset passes through the same WebGL ink-remapping & paper shader | Brush weight, paper tint, and ink density drift between generations |
| **Editability** | Tweak a single SVG path or shader uniform to fix silhouettes or accents | Inpainting is stochastic; hard to adjust exact joint angles |
| **Detail Ceiling (Trade-off)** | **Limited by vector complexity**: less suited for hyper-detailed anatomy or painterly realism | Rich organic detail; ideal for key art, portraits, and static illustrations |

---

## How the 3-Stage Pipeline Works

```mermaid
flowchart LR
    A["1. LLM Outputs Modular SVG\n(Silhouettes + Tonal Contrast + Accent Colors)"] --> B["2. WebGL Sumi-e Baker\n(Sobel Flying-White + 4-Stage Ink + Paper Grain)"]
    B --> C["3. Godot Skeletal Rig & Shader\n(Node2D Bone Hierarchy + World-Space Paper Tooth)"]
```

1. **LLM Outputs Structured SVG** (`prompts/svg_character_part_prompt.md`): The LLM doesn't try to simulate brush physics in raw XML. It outputs clean silhouettes with transparent backgrounds (`alpha < 0.03`), tonal contrast (dark base, midtone, bright highlight), and saturated accent colors (red for cinnabar, teal/gold for jade/gold).
2. **Offline WebGL Sumi-e Baker** (`tools/bake_ink.py`): Zero-dependency Python script launching headless Chrome with a WebGL fragment shader:
   - **Sobel Flying-White Outlines**: Computes luminance & alpha silhouette gradients, modulated by directional brush noise.
   - **4-Stage Ink Remapping**: Maps `luma(src.rgb)` + Xuan paper grain into Charred Ink (`焦墨`), Heavy Ink (`浓墨`), Light Ink (`淡墨`), and Paper Negative Space (`留白`).
   - **Mineral Pigment Accents**: Preserves high-saturation regions as Cinnabar or Jade/Gold.
3. **Godot Skeletal Rig & Runtime Shader** (`godot/`):
   - `oblique_character_rig.gd` attaches baked transparent PNG parts onto a `Node2D` bone hierarchy (`_hip_pivot → _torso_pivot → _head_pivot / limbs`).
   - `ink_character.gdshader` blends world-space paper tooth, softens sticker-like edges (`inner_rim`), and supports hit flash, aura glow, and ink slice dissolve.

---

## Quickstart

Requires Python 3.9+ (stdlib only) and Google Chrome / Chromium installed locally.

```bash
# Bake sample SVGs in examples/svg/ to examples/baked_png/
python3 tools/bake_ink.py

# Customize input/output, resolution, and pigment palette
python3 tools/bake_ink.py --input examples/svg --output examples/baked_png --size 512 --palette auto

# Open visible Chrome preview
python3 tools/bake_ink.py --open
```
