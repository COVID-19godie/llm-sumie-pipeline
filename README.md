# LLM Sumi-e Pipeline | 不依赖扩散模型的 LLM 水墨画风游戏管线

[English Version](README_EN.md) | 中文说明

一套面向 2D 游戏开发的**零扩散模型（No Diffusion / No GPU VRAM）水墨美术管线**：  
用 **LLM 生成结构化 SVG** → 通过 **Headless WebGL 水墨着色器离线烘焙** → 在 **Godot 中进行骨骼拼接与宣纸融合渲染**。

---

## 为什么不用扩散模型？（LLM + 程序化渲染 vs. 扩散模型）

在独立游戏开发里，水墨画风如果直接用 Stable Diffusion / Flux / Midjourney，往往会遇到**“单张好看，进游戏难用”**的问题。这套管线选择让 **LLM 负责语义与几何结构，Shader 负责水墨笔触与宣纸质感**：

| 维度 | LLM + SVG + 程序化水墨管线 | 扩散模型（SD / Flux / MJ） |
| :--- | :--- | :--- |
| **硬件与成本** | 无需本地显卡/VRAM，纯 CPU + 无头浏览器秒级批处理 | 需要高显存 GPU 或持续付费生图 API |
| **可控性与拆件** | 天然输出矢量分部件（头/躯干/四肢/武器），可直接绑骨骼 | 整图生成，拆件需要额外抠图/分层，关节处容易穿帮 |
| **画风一致性** | **极高**：所有资产经过同一套 WebGL 墨色重映射与纸纹 Shader | 容易出现笔触粗细、宣纸底色、水墨浓淡不一致 |
| **可迭代性** | 改代码/改 SVG 节点即可精确微调轮廓或局部颜色 | 局部重绘随机性强，难以精确控制某一条衣褶或兵器角度 |
| **细节上限（短板）** | **受限于矢量几何复杂度**，复杂人体透视、写实肌肉与极繁工笔细节不如扩散模型 | 画面表现力极强，适合概念原画、立绘背景、复杂插画 |

> **一句话总结**：扩散模型擅长“一张惊艳的静帧插画”，而 **LLM + SVG + Shader** 擅长“风格统一、可拆件动画、低成本批量生产的程序化游戏资产”。

---

## 管线三步走

```mermaid
flowchart LR
    A["1. LLM 生成分部件 SVG\n(轮廓 + 明暗色块 + 颜色信号)"] --> B["2. WebGL 离线水墨烘焙\n(Sobel 飞白描边 + 四阶墨色 + 宣纸噪点)"]
    B --> C["3. Godot 骨骼拼接与运行时 Shader\n(Node2D 层级骨骼 + 世界空间纸纹咬色)"]
```

### 第一步：LLM 生成结构化 SVG（`prompts/svg_character_part_prompt.md`）
LLM 不需要直接“画”出毛笔飞白和宣纸肌理，它只需要做好自己最擅长的事——**输出几何造型、明暗层次与颜色倾向**：
- 保持背景完全透明（无底色 `<rect>`），让程序通过 `Alpha < 0.03` 自动去背；
- 用明确的深浅色块区分受光与背光（供后续亮度重映射）；
- 用高饱和红/青/金作为矿物颜料信号（供后续点染朱砂或青玉鎏金）。

### 第二步：离线 WebGL 水墨烘焙（`tools/bake_ink.py`）
零第三方 Python 依赖，启动本地无头 Chrome 运行 WebGL 片元着色器，把任意 SVG 转为水墨透明 PNG：
1. **Sobel 飞白轮廓**：对亮度和 Alpha 剪影做 Sobel 边缘检测，叠加方向性噪声，自动生成枯笔飞白外框；
2. **四阶墨色重映射**：将原图亮度 `luma(src.rgb)` 加上宣纸纤维噪点，平滑映射到 **焦墨 → 浓墨 → 淡墨 → 宣纸留白**；
3. **矿物点彩**：保留高饱和区域，按阵营/调色盘混入 **朱砂**（`cinnabar`）或 **青玉/鎏金**（`jade`）。

### 第三步：骨骼拼接与运行时纸纹融合（`godot/`）
- **骨骼拼接**（[godot/oblique_character_rig.gd](godot/oblique_character_rig.gd)）：将烘焙好的透明部件 PNG 挂到 `_hip_pivot → _torso_pivot → _head_pivot / _arm_b / _leg_b` 等 `Node2D` 骨骼层级上，按逻辑枢轴对齐，实现走路、挥砍、飘带等 2.5D 骨骼动画。
- **运行时融合**（[godot/ink_character.gdshader](godot/ink_character.gdshader)）：在世界空间采样宣纸纤维与折痕咬色，让部件边缘产生微渗效果（破除“贴纸感”），并支持受击闪白、气场光环与水墨斩断溶解。

---

## 快速开始

### 1. 环境要求
- Python 3.9+（仅使用标准库，无需 `pip install`）
- 本地已安装 Google Chrome 或 Chromium

### 2. 运行离线水墨烘焙

```bash
# 将 examples/svg/ 下的示例 SVG 烘焙到 examples/baked_png/
python3 tools/bake_ink.py

# 自定义输入输出目录、分辨率与矿物色盘
python3 tools/bake_ink.py --input examples/svg --output examples/baked_png --size 512 --palette auto

# 打开可见 Chrome 窗口实时预览烘焙对比
python3 tools/bake_ink.py --open
```

---

## 仓库结构

```text
.
├── README.md                              # 中文教程与说明
├── README_EN.md                           # English tutorial & documentation
├── prompts/
│   └── svg_character_part_prompt.md       # LLM 生成水墨 SVG 的 System Prompt 模板
├── tools/
│   └── bake_ink.py                        # 零依赖 Headless WebGL 水墨烘焙器
├── examples/
│   ├── svg/                               # 示例 SVG（饕餮、相柳、白泽、麒麟）
│   └── baked_png/                         # 烘焙后的透明水墨 PNG 成品
├── godot/
│   ├── oblique_character_rig.gd           # Godot 2.5D 骨骼拼接参考脚本
│   └── ink_character.gdshader             # Godot 运行时宣纸融合与水墨着色器
└── docs/
    ├── FORUM_POST_ZH.md                   # 中文论坛帖文草稿（Linux.do / V2EX / 掘金）
    └── FORUM_POST_EN.md                   # English forum post draft (Reddit / HN)
```
