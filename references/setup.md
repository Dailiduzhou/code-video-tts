# 环境与模型

工作目录 `~/code/tts`（`TTS_ROOT` 可覆盖）。两条路线，模型和踩坑都不同。

## 路线选择

| | 原版 GPT-SoVITS v4 | OminiX-MLX v2 |
|---|---|---|
| 采样率 | 48 kHz | 32 kHz |
| 单句耗时 | 约 3–4 s | 约 1.5 s |
| 说话人相似度（对参考音频） | 0.88–0.90 | 0.76–0.85 |
| 长句可懂度（Whisper 转写） | 几乎全对 | 后半句无法辨认 |
| 用到的权重 | 全部原始权重（微调 GPT + v4 LoRA） | 微调 GPT + 官方 v2 SoVITS |

**默认走 v4**——它才用得上你的 v4 SoVITS 微调音色。MLX 只在要快速预览时用。

相似度低于 1.3 秒的片段两边都会掉到 0.71–0.83，是短音频嵌入的局限，不是配置问题。

## 语音包（manbo）

| 文件 | 说明 |
|---|---|
| `voice/GPT_weights_v4/诗歌剧-e15.ckpt` | T2S（GPT）微调权重，15 epoch，基座 `s1v3.ckpt` |
| `voice/SoVITS_weights_v4/诗歌剧_e6_s2370_l32.pth` | SoVITS **v4 + LoRA**（`lora_rank=32`，基座 `gsv-v4-pretrained/s2Gv4.pth`） |
| `work/ref_mono.wav` | 参考音频（原始是双声道，已转单声道） |
| 参考文本 | `有些人，见了面也不知该说些什么` |

`.pth` 开头两字节是 `0x30 0x34`（ASCII "04"），这是 GPT-SoVITS 自己的版本标记
（`head2version` 里 `b"04" → ["v2","v4",True]`），**不是文件损坏**。普通 `torch.load` 会报错，
GPT-SoVITS 的 `load_sovits_new()` 会自动补 `PK` 前缀——直接用原文件，别"修复"它。

## v4 路线

环境：`.venv-gsv/`（torch 2.15 + torchaudio 2.11，MPS，`is_half=False`），仓库在 `GPT-SoVITS/`。

模型：
- `chinese-hubert-base`、`chinese-roberta-wwm-ext-large`
- `gsv-v4-pretrained/{s2Gv4.pth, vocoder.pth}`
- `text/G2PWModel/`（第三方镜像 `iqt-voice/G2PWModel`）
- `pretrained_models/sv/`（只用于相似度评测）

v4 LoRA 的加载顺序：先加载 `s2Gv4.pth` 底模，再用 PEFT 套 LoRA 加载你的权重。

**nltk 数据**（v4 的英文 g2p 用，缺了会在合成中途抛 `LookupError`）：
`cmudict`、`averaged_perceptron_tagger_eng`。`scripts/tts.sh` 开头会先查，缺了给命令而不是堆栈：

```bash
cd ~/code/tts
NLTK_ALLOW_PROXIED_URLOPEN=1 .venv-gsv/bin/python -c \
  "import nltk; [nltk.download(r) for r in ('cmudict','averaged_perceptron_tagger_eng')]"
```

新版 nltk 默认禁止走代理下载，要加 `NLTK_ALLOW_PROXIED_URLOPEN=1`；`python -m nltk.downloader` 会交互式问目录，
非交互环境用上面这种 `nltk.download()` 的写法。

踩过的坑（`gsv_srt.py` 已经处理了大部分，改环境时要留意）：
- 补装 `matplotlib`、`jieba_fast`、`resampy`
- torchaudio ≥ 2.9 的 `load` 依赖 torchcodec → 驱动脚本里用 soundfile 垫片替换
- `fast_langdetect` 需要缓存目录 `GPT_SoVITS/pretrained_models/fast_langdetect/`（首次运行自动下载）
- 所有模型路径相对仓库根目录解析 → 脚本内先 `chdir` 到 `GPT-SoVITS/`

## MLX 路线

`scripts/tts.sh --mlx` 会覆盖 `HOME` 和 `GPT_SOVITS_MODEL_DIR`，否则会去 `~/.OminiX` 找不到模型。

跑通需要的 5 个修复（已做好，换机器要重做）：

1. **编译失败**：`ort` 被解析到 rc.15（`Session::builder()` 签名变了）→
   `cargo update -p ort --precise 2.0.0-rc.11`
2. **MLX 报 `Failed to load the default metallib`**：预编译 mlx 只在可执行文件同级目录找
   `mlx.metallib`，构建脚本放在 `target/release/` → 复制到 `target/release/examples/`
3. **参考音频是双声道**：加载器不混音 → 转单声道 `work/ref_mono.wav`
4. **缺 G2PW 多音字模型** → 下载到 `~/.dora/models/primespeech/G2PWModel/`
   （实际放在 `work/home/...`，通过 `HOME` 覆盖）
5. **模型目录**：用 `GPT_SOVITS_MODEL_DIR` 指定（代码默认 `~/.OminiX/models/gpt-sovits-mlx`，
   和 setup 脚本的输出路径不一致）

MLX-Audio **完全不支持 GPT-SoVITS**（官方模型列表里没有任何 sovits 条目），
所以这套权重在 MLX-Audio 里用不了，只能用它的零样本克隆模型另起一套。

## 目录占用

| 目录 | 大小 |
|---|---|
| `GPT-SoVITS/` | 3.2 GB |
| `.venv-gsv/` | 1.3 GB |
| `work/` | 7.0 GB（含 MLX 那套 3.7 GB 模型与 HF 缓存） |
| `OminiX-MLX/` | 1.6 GB |
| `voice/` | 241 MB |
