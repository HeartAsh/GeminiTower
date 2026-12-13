# 全明星 AI 娘统一像素素材包 (AI Girls Pixel Sprite Pack)

本素材包以 **GLM / Qwen / Claude** 为统一画风基准（~2.4 头身比、正面立绘站姿、统一脚底基线、清晰 1px 深色轮廓、纯透明 PNG 背景），补齐并对齐了全部 **8 位 AI 娘人形态**角色，方便其他独立游戏与像素游戏开发者直接导入使用。

## 包含角色（8 位全齐）
1. `glm` — GLM 狐狸女仆娘（基准）
2. `qwen` — Qwen 紫发星商娘（基准）
3. `claude` — Claude 橙光妖精娘（基准）
4. `kimi` — Kimi 银发星空月律娘（无武器、已重做对齐头身比与像素网格）
5. `gpt` — GPT 白龙娘（人形态：弯角、龙翼、龙尾、白色中式长礼服）
6. `deepseek` — DeepSeek 深海鲸鱼女仆娘（人形态：大呆毛、鲸鱼鳍耳、小蓝鲸围裙、鲸鱼尾）
7. `gemini` — Gemini 四色星猫娘（人形态：粉金异瞳、四色星发饰、星穹偶像装、猫耳猫尾）
8. `grok` — Grok 哥特金发双马尾娘（无武器单独站立版：弯月小王冠、蝙蝠蝴蝶结、蓝瞳、黑红哥特裙）

## 三个游戏应用像素规格档位 + 原生母版
| 目录 | 分辨率 | 精灵表（8人横排） | 推荐游戏应用场景 |
| :--- | :--- | :--- | :--- |
| `24x24/` | **24×24 px** | `sheet_all8_24x24.png` (192×24) | 经典魔塔、Pico 复古 Roguelike 地牢、小地图图标、UI 迷你徽章 |
| `48x48/` | **48×48 px** | `sheet_all8_48x48.png` (384×48) | **主流独立 2D RPG 黄金标准**（RPG Maker MV/MZ、俯视角战棋、横版动作/解谜） |
| `96x96/` | **96×96 px** | `sheet_all8_96x96.png` (768×96) | HD-2D 角色立绘、像素对话头像、肉鸽卡牌/选人界面、高精战斗演出 |
| `64x64_master/` | **64×64 px** *(附赠母版)* | `sheet_all8_64x64_master.png` (512×64) | 与原画逻辑网格 1:1 对应的母版，最适合拖进 Aseprite 直接二次编辑/补帧动画 |

## 游戏引擎导入建议
- **Godot 4**：导入面板关闭 `Mipmaps`，节点 `CanvasItem -> Texture -> Filter` 设为 `Nearest`。
- **Unity**：Texture Type 选 `Sprite (2D and UI)`，`Filter Mode = Point (no filter)`，`Compression = None`。
- **RPG Maker MV / MZ**：直接使用 `48x48/` 档位即可无缝匹配标准 48px 格子。
- **预览图**：
  - `ALL8_SHOWCASE_PREVIEW.png`：96px / 48px / 24px 三档全员对比总览图。
  - `ALL8_64PX_LINEUP_GRAY.png`：8 位全员 64px 同网格灰底全家福。
