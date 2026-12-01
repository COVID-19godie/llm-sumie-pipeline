# English AI / GameDev Forum Post Guide & Draft

## Recommended Subreddits / Communities

1. **r/LocalLLaMA** (or **r/LLMDevs**): Emphasize *zero diffusion / zero VRAM*, structured SVG generation by LLMs + deterministic shader post-processing.
2. **r/godot**: Emphasize the Godot 2D skeletal rig + world-space Xuan paper shader (`ink_character.gdshader`).
3. **Hacker News (Show HN)**: Clean, technical title without hype; focus on the WebGL Sobel/tonal-remapping trick.

---

## Ready-to-Post Draft

**Suggested Title:**  
`Show HN / Devlog: Zero-Diffusion Chinese Sumi-e (Ink-Wash) Game Art Pipeline using LLMs + SVG + WebGL Shaders`

---

### Post Body

When building a 2D Chinese ink-wash (Sumi-e) game in Godot, diffusion models (Stable Diffusion / Flux / Midjourney) often look great for single illustrations but break down in production:
- **Hard to rig**: Flat raster outputs require manual segmentation and inpainting to separate limbs for skeletal animation.
- **Style drift**: Ink density, brush thickness, and paper tint shift across generations.
- **VRAM / API cost**: Heavy GPU requirements or recurring inference costs.

Instead, we built a **zero-diffusion, zero-VRAM pipeline** where **LLMs only handle geometry/structure (SVG)**, and **Shaders handle all the ink-wash aesthetics**:

1. **LLM -> Modular SVG (`prompts/svg_character_part_prompt.md`)**:  
   The LLM doesn't try to simulate brush physics in XML. It outputs clean silhouettes with transparent backgrounds, high tonal contrast (dark base, midtone, highlight), and saturated accent colors (acting as mineral pigment signals).
2. **Offline Headless WebGL Sumi-e Baker (`tools/bake_ink.py`)**:  
   A zero-dependency Python script launches headless Chrome with a WebGL fragment shader that:
   - Runs **Sobel edge + alpha silhouette detection** modulated by directional brush noise to create flying-white (`飞白`) outlines.
   - Remaps pixel luminance + paper grain into **4 Sumi-e ink stages** (Charred Ink → Heavy Ink → Light Ink → Paper Negative Space).
   - Preserves high-saturation regions as **Cinnabar** or **Jade/Gold** accents.
3. **Godot Skeletal Rig & Runtime Paper Shader (`godot/`)**:  
   Baked transparent PNG parts are attached to a `Node2D` bone hierarchy (`oblique_character_rig.gd`), while `ink_character.gdshader` blends world-space paper tooth and softens edges so parts don't look like flat stickers.

#### Trade-offs vs. Diffusion Models

- **Pros**: Zero GPU/VRAM required; natively modular for skeletal rigging; 100% deterministic style consistency; deterministic surgical edits via SVG paths.
- **Cons**: Limited by vector complexity—diffusion models still win for hyper-detailed anatomy, painterly realism, and complex key art.

Full source code, System Prompt template, sample SVGs/PNGs, and Godot scripts are open-sourced here:  
`https://github.com/COVID-19godie/llm-sumie-pipeline` (replace with your exact repo URL once created)
