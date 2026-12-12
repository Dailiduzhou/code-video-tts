# report.json 与时长回灌

`scripts/tts.sh` 跑完会产出：

| 文件 | 内容 |
|---|---|
| `timeline.wav` | 混好的整条配音（每段按字幕起点摆放） |
| `segments/*.wav` | 每段单独的音频（缓存用） |
| `aligned.srt` | 实际起止时间（起点来自字幕槽位，终点 = 起点 + 实际音频长度） |
| `report.json` | 每段的诊断数据 |

## report.json

```json
{
  "sample_rate": 48000,
  "total_duration": 12.5,
  "cues": [
    { "index": 1, "text": "…", "start": 1.0, "slot": 2.7,
      "duration": 2.706, "speed": 1.063, "status": "fit" }
  ]
}
```

| 字段 | 含义 |
|---|---|
| `start` | 这段的摆放起点（= 字幕槽位的起点） |
| `slot` | 字幕槽位时长 |
| `duration` | 实际合成出来的音频长度 |
| `speed` | 实际用的语速（1.0 = 自然；>1 = 被加速） |
| `status` | `synth` 自然语速就放得下 / `fit` 加速后放得下 / `overflow` 加速到上限仍超出 |

`cues[]` 按序号对应 `script.yaml` 的 `segments` 顺序。

## 怎么判断要不要放宽

```bash
bun <code-video-master>/scripts/check-tts-report.mjs <project> --report <out-dir>/report.json
```

它会标出两类问题并给出建议时长（语速回到 1.0 需要多长 = `duration × speed`，再加 0.2 s 余量）：

- **`status: overflow`** —— 加速到 `--fit-max`（默认 1.30）仍然超出，音频会压到下一条上
- **`speed > 1.15`** —— 加速过多。实测 1.22 倍时后半句可懂度明显下降

改 `script.yaml` 里对应段落的 `duration`，然后：

```bash
bun <code-video-master>/scripts/build-timeline.mjs <project>     # 重新出 tts.srt
scripts/tts.sh --srt <project>/build/tts.srt --out-dir <out-dir> # 重跑（缓存命中，很快）
```

TTS 的片段缓存按「序号 + 内容哈希（文本、语速、种子、参考音频、模型路径）」命名，
所以**只改时间轴不会重新合成**，改一条文本也只重算那一条。实测（4 条字幕，v4）：

| 场景 | 耗时 |
|---|---|
| 首次（6 次合成，含 2 次 fit 重试） | 32.8 s |
| 原样重跑（全命中缓存） | 7.4 s（几乎全是模型加载） |
| 只改时间轴 | 7.4 s |
| 改 1 条文本 | 12.3 s |

## 为什么要估宽

字幕槽位太短时，TTS 只能靠加速硬塞。实测 7 个字塞进 1.0 秒、加速到 1.22 倍，
可懂度就明显下降了；到 1.30 倍上限还塞不下就是 `overflow`，音频直接压到下一条上——
**视频侧救不了**，只能放宽槽位或精简文案。

所以写 `script.yaml` 时时长宁可估宽。放宽之后重跑 TTS 很便宜（走缓存）。

## 混音

```bash
# code-video-master 的成片没有音轨，直接把配音铺上去
python3 <ffmpeg-skill>/scripts/audio.py <project>/out.mp4 \
    --music <out-dir>/timeline.wav
```

`--music` 是"垫在下面混音"；成片本来就没有音轨，所以它就是唯一的音频。
之后按需要走 `loudness.py` 归一化（`report.json` 里的 `sample_rate` 是 48 kHz，v4 路线）。
