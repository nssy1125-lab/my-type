# 给 AI 助手（Claude、Codex 和其他）

这个文件夹是 MY TYPE，一个 Mac 听写 App（Swift，选单列）。打开这里的人多半**不会写程式，是要你帮忙装**。用他的语言回答，讲结果，不要讲程式。

## 帮他装

照 [INSTALL.md](INSTALL.md) 的顺序：`xcode-select --install`、Homebrew、`brew install uv`，再在这个文件夹跑 `./install.sh`。

- 要密码、要他按「允许」或打开辅助功能的地方，停下来给他自己做。
- **不要叫他把 Claude API key 贴给你。** 告诉他在 App 的「设置 › 账户」自己贴。
- MY TYPE 开着时 `install.sh` 会拒绝，请他先在选单列图标按「结束 MY TYPE」。
- 装完告诉他：到「应用程序」打开，允许麦克风，打开辅助功能，填 key，按住 Left Ctrl 讲话。

## 他要你改 App

只有他说要改功能或界面时才动 `Sources/`。`swift build` 检查，改完请他结束 MY TYPE，再跑 `./install.sh`。

- 听写：`Resources/listen.py`（mlx-whisper），由 `Listener.swift` 用 uv 开。
- 整理、翻译、提问的提示词：`Sources/MYType/AI.swift`。
- 资料：`~/Library/Application Support/MY TYPE`。测试时设 `MYTYPE_HOME` 指到别的文件夹，不要动他的历史记录。
