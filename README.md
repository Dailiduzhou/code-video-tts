# code-video-tts

给 [code-video-master](https://github.com/Dailiduzhou/code-video-master) 产出的代码讲解视频配旁白：
把 `build/tts.srt` 送进 GPT-SoVITS 合成配音，体检每段语速和溢出，把超时的字幕时长回灌给 code-video-master 重新对时，
最后把 `timeline.wav` 混进成片。

## 安装

需要 Node.js 22.20+（`npx skills` 的要求）。在项目目录里执行：

```bash
npx skills add Dailiduzhou/code-video-tts
```

交互式选择装到哪个 agent；默认装到当前项目，加 `-g` 装到用户目录。常用变体：

```bash
npx skills add Dailiduzhou/code-video-tts --list          # 先看仓库里有哪些 skill，不安装
npx skills add Dailiduzhou/code-video-tts -a claude-code  # 指定 agent
npx skills add Dailiduzhou/code-video-tts -g -y           # 全局、非交互
```

项目级安装会记进 `skills-lock.json`，提交后换机器用 `npx skills install` 还原。

## 前置：先在本地跑通 GPT-SoVITS

这个 skill 只是驱动层，**模型和权重不随仓库分发**。默认路线（原版 v4，48 kHz）要求本机已经装好
`~/code/tts` 那套环境：GPT-SoVITS 仓库、`.venv-gsv`、微调权重、参考音频和 nltk 数据。
步骤和踩过的坑见 `references/setup.md`，换机器要按那份重做。
`--mlx` 走 OminiX-MLX v2（32 kHz），音质和可懂度不如 v4，只适合快速预览。

## 用法

```bash
TTS=~/code/tts/.agents/skills/code-video-tts

# 1. 合成配音
$TTS/scripts/tts.sh --srt <project>/build/tts.srt --out-dir <project>/build/tts

# 2. 体检：找出加速过多或溢出的段落，给出该放宽到多少秒
bun <code-video-master>/scripts/check-tts-report.mjs <project> --report <project>/build/tts/report.json

# 3. 有告警 → 改 script.yaml 对应段落的 duration → 重跑 build-timeline + 第 1 步（走缓存，很快）

# 4. 混音（交给 ffmpeg-skill）
python3 <ffmpeg-skill>/scripts/audio.py <project>/out.mp4 --music <project>/build/tts/timeline.wav
```

`report.json` 怎么读、时长怎么回灌见 `references/report.md`。

## 更新与卸载

```bash
npx skills check                    # 看有没有新版本
npx skills update code-video-tts    # 更新
npx skills remove code-video-tts    # 卸载
```

## License

MIT
