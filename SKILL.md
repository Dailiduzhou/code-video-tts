---
name: code-video-tts
description: 给 code-video-master 产出的代码讲解视频配旁白——把 build/tts.srt 送进 GPT-SoVITS（原版 v4 或 OminiX-MLX）合成配音，体检每段语速和溢出，把超时的字幕时长回灌给 code-video-master 重新对时，最后把 timeline.wav 混进成片。只要用户提到给讲解视频配音、加旁白、TTS、把字幕变成语音、配音和字幕对齐、语速太快/字幕时间不够，就用这个技能。
---

# code-video-tts

code-video-master 出画面和字幕时间轴，这个技能出声音并把两边对齐。
**TTS 模型本身不在这条链路之外**——用的是 `~/code/tts` 里已经跑通的两套 GPT-SoVITS。

## 前置

- code-video-master 已经跑完 `build-timeline`，有 `<project>/build/tts.srt`（送 TTS 的文本）
- `~/code/tts` 的环境是好的（见 `references/setup.md`；换机器要重做里面的修复）

## 工作流

```bash
TTS=~/code/tts/.agents/skills/code-video-tts

# 1. 合成配音（默认原版 v4；--mlx 走 OminiX-MLX v2）
$TTS/scripts/tts.sh --srt <project>/build/tts.srt --out-dir <project>/build/tts

# 2. 体检：找出加速过多 / 溢出的段落，给出该放宽到多少秒
bun ~/code/code-video-master/scripts/check-tts-report.mjs <project> \
    --report <project>/build/tts/report.json

# 3. 有告警 → 改 script.yaml 对应段落的 duration → 重跑 build-timeline + 第 1 步
#    （TTS 缓存按内容哈希，只改时间轴不会重新合成，很快）

# 4. 画面按最终时间轴渲染
cd ~/code/code-video-master && bun scripts/render.mjs <project> [--shards N]
python3 <ffmpeg-skill>/scripts/sequence.py --dir <project>/build/frames \
    --pattern "frame_%05d.png" --fps 60 -o <project>/out.mp4

# 5. 混音
python3 <ffmpeg-skill>/scripts/audio.py <project>/out.mp4 \
    --music <project>/build/tts/timeline.wav
```

## 几条硬约束

- **默认走 v4**。它才用得上 v4 SoVITS 的微调音色；MLX 是 v2 + 3 秒参考音频的少样本克隆，
  相似度 0.76–0.85，长句后半段听不清。只在要快速预览时用 `--mlx`。
- **时长宁可估宽**。`--fit` 靠加速把音频塞进槽位：实测 1.22 倍以上可懂度明显下降，
  1.30 倍是上限，超了标 `overflow`，音频压到下一条上——视频侧救不了，只能放宽槽位或精简文案。
- **只改时间轴不用重新合成**。缓存键是「序号 + 内容哈希（文本、语速、种子、参考音频、模型路径）」，
  改 `duration` 走缓存；改文案只重算那一条。
- **别"修复" `.pth` 权重**。开头两字节 `0x30 0x34` 是 GPT-SoVITS 的版本标记，不是损坏。
- **混音交给 ffmpeg-skill**（`audio.py --music`），不要自己拼 ffmpeg 命令。

## 参考文件

| 文件 | 什么时候读 |
|---|---|
| `references/setup.md` | 换机器 / 环境坏了 / 想换语音包 / 想知道两条路线差在哪 |
| `references/report.md` | 看 `report.json`、判断要不要放宽时长、混音 |

## 产物

| 文件 | 内容 |
|---|---|
| `build/tts/timeline.wav` | 整条配音（每段按字幕起点摆放） |
| `build/tts/segments/*.wav` | 每段单独音频（缓存） |
| `build/tts/aligned.srt` | 实际起止时间 |
| `build/tts/report.json` | 每段的 `start` / `slot` / `duration` / `speed` / `status` |

## 规格

- v4：48 kHz，单句约 3–4 s；MLX：32 kHz，单句约 1.5 s
- 每条字幕固定种子（`--seed + 序号`），结果可复现
- 4 条字幕实测：首次 32.8 s，全命中缓存 7.4 s，只改时间轴 7.4 s，改 1 条文本 12.3 s
