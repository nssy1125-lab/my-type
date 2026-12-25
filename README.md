# MY TYPE

免费、开源的 Mac 听写 App。按住一个键讲话，放开，整理好的文字就打在光标的位置：口头禅删掉，讲错又改口的只留最后的意思，中英夹杂照样夹杂。用起来像 Typeless，不用订阅。

- **听写**在你的 Mac 上跑（Whisper large-v3-turbo），录音不上传。
- **整理、翻译、提问**用你自己的 Claude API key，按用量付费。key 存在 Mac 的钥匙圈，不会写进任何文件。

## 能做什么

- **口述**：按住 Left Ctrl 讲，放开就贴到光标的位置。快按一下就一直听，再按一下结束，Esc 取消。
- **翻译**：Left Ctrl + Left Shift，贴上的是译文（设置里选最多 3 种目标语言）。
- **随便问**：Left Ctrl + Space 问问题，答案出现在右上角。先选取文字再讲「改正式一点」，会直接取代。
- **首页**：口述字数、节省时间、速度、总时间、连续天数、每日热力图。
- **自动排版**：讲了几件事会分行列出，长的话会分段。
- **历史记录**：可选保存多久；失败或无声的可以重试，以前讲的也可以「重新整理」。
- **词典**：手动加的和自动学到的词，听写和整理都照这个写。常被听错的写法也会记下来，下次直接改对。
- **个性化**：每种 App（聊天、邮件、AI 助手、笔记）各有语气，可改；也可写下自己的写作习惯。
- **设置**：快捷键可改、讲的语言、麦克风、交互声音、讲话时静音、悄悄话模式、外观、开机启动、Dock。

## 安装

需要 Apple 芯片的 Mac（M1 或更新）、macOS 14 或更新、大约 3 GB 空间（大半是听写模型），还有一个 Claude API key。

**在用 Claude Code 或 Codex 的话，叫它装就好**，要说的那句在 [一步一步安装](INSTALL.md)，自己装也看那里。

用过终端机的话：

```bash
xcode-select --install
brew install uv
git clone https://github.com/nssy1125-lab/my-type.git ~/my-type
cd ~/my-type && ./install.sh
```

装好后到「应用程序」打开 MY TYPE：

1. 允许用麦克风。
2. 到「系统设置 › 隐私与安全性 › 辅助功能」打开 MY TYPE，它才能把字打进别的 App。
3. 在 MY TYPE 的「设置 › 账户」贴上 Claude API key（到 [platform.claude.com](https://platform.claude.com/settings/keys) 建，要先在那里加一点额度）。

第一次听写会下载语音模型（约 1.6 GB），之后不用联网就能听写。

更新：在选单列的图标按「结束 MY TYPE」，`git pull`，再跑一次 `./install.sh`。历史记录和词典不会动。

App 没有 Apple 开发者签名，所以要在自己的电脑上建；直接把建好的 App 传给别人，macOS 会挡。

## 资料放在哪里

`~/Library/Application Support/MY TYPE`（history.json、dictionary.json）。只在你的电脑。

## 从 Typeless 搬历史

先结束 MY TYPE，复制一份 `~/Library/Application Support/Typeless/typeless.db`，再跑：

    python3 scripts/import_typeless.py <复制出来的 typeless.db>

只读 Typeless 的复制档；已经有的记录（同一个 id）不会重复。Typeless 的词典存在它的云端，本机没有，搬不了。

跟 Typeless 一起开的话，两个都会被 Left Ctrl 叫起来，在设置里把其中一个换成别的键。

## 授权

MIT
