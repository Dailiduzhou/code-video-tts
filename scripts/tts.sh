#!/usr/bin/env bash
# SRT → 配音时间轴。默认走原版 GPT-SoVITS v4（音质好、48 kHz）；--mlx 走 OminiX-MLX v2（快、32 kHz、音质差）。
#
#   scripts/tts.sh --srt <tts.srt> --out-dir <dir> [--mlx] [--no-fit] [--speed N] [--seed N]
#
# 环境变量可覆盖默认的语音包：
#   TTS_ROOT   tts 工作目录（默认 ~/code/tts）
#   TTS_GPT    T2S 权重（默认 manbo 的 诗歌剧-e15.ckpt）
#   TTS_SOVITS SoVITS 权重（默认 manbo 的 诗歌剧_e6_s2370_l32.pth）
#   TTS_REF    参考音频（默认 work/ref_mono.wav，单声道）
#   TTS_REF_TEXT 参考音频文本
set -euo pipefail

TTS_ROOT="${TTS_ROOT:-$HOME/code/tts}"
SRT=""
OUT=""
ROUTE="v4"
FIT="--fit"
SPEED="1.0"
SEED="1234"

while [ $# -gt 0 ]; do
  case "$1" in
    --srt) SRT="$2"; shift 2 ;;
    --out-dir) OUT="$2"; shift 2 ;;
    --mlx) ROUTE="mlx"; shift ;;
    --no-fit) FIT=""; shift ;;
    --speed) SPEED="$2"; shift 2 ;;
    --seed) SEED="$2"; shift 2 ;;
    *) echo "未知参数：$1" >&2; exit 2 ;;
  esac
done

[ -n "$SRT" ] && [ -n "$OUT" ] || { echo "用法：tts.sh --srt <tts.srt> --out-dir <dir> [--mlx] [--no-fit] [--speed N]" >&2; exit 2; }

GPT="${TTS_GPT:-voice/GPT_weights_v4/诗歌剧-e15.ckpt}"
SOVITS="${TTS_SOVITS:-voice/SoVITS_weights_v4/诗歌剧_e6_s2370_l32.pth}"
REF="${TTS_REF:-work/ref_mono.wav}"
REF_TEXT="${TTS_REF_TEXT:-有些人，见了面也不知该说些什么}"

# 先把路径转成绝对路径：下面会 cd 到 TTS_ROOT
mkdir -p "$OUT"
SRT="$(cd "$(dirname "$SRT")" && pwd)/$(basename "$SRT")"
OUT="$(cd "$OUT" && pwd)"

cd "$TTS_ROOT"

if [ "$ROUTE" = "v4" ]; then
  # v4 的英文 g2p 依赖 nltk 数据，缺了会在合成中途抛 LookupError，先查一次给个明白话
  if ! .venv-gsv/bin/python -c "import nltk; nltk.data.find('corpora/cmudict'); nltk.data.find('taggers/averaged_perceptron_tagger_eng')" 2>/dev/null; then
    echo "缺 nltk 数据（cmudict / averaged_perceptron_tagger_eng），先补：" >&2
    echo "  cd $TTS_ROOT && NLTK_ALLOW_PROXIED_URLOPEN=1 .venv-gsv/bin/python -c \"import nltk; [nltk.download(r) for r in ('cmudict','averaged_perceptron_tagger_eng')]\"" >&2
    exit 1
  fi
  .venv-gsv/bin/python gsv_srt.py \
    --srt "$SRT" --out-dir "$OUT" \
    --gpt "$GPT" --sovits "$SOVITS" \
    --ref "$REF" --ref-text "$REF_TEXT" \
    --speed "$SPEED" --seed "$SEED" $FIT
else
  # MLX 版要覆盖 HOME 和模型目录，否则会去 ~/.OminiX 找不到模型
  export HOME="$TTS_ROOT/work/home"
  export GPT_SOVITS_MODEL_DIR="$HOME/.dora/models/primespeech/gpt-sovits-mlx"
  ./OminiX-MLX/target/release/examples/srt_timeline \
    --srt "$SRT" --out-dir "$OUT" \
    --ref "$REF" --ref-text "$REF_TEXT" \
    --t2s work/manbo_gpt.safetensors --mlx-vits \
    --speed "$SPEED" $FIT
fi

echo "→ $OUT/timeline.wav  $OUT/report.json  $OUT/aligned.srt  $OUT/segments/"
