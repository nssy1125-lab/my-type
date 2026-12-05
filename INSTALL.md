# 一步一步安装 MY TYPE

没写过程式也可以照做。第一次大约 15 到 30 分钟，多数时间在等下载。

## 最省事：叫 AI 帮你装

已经在用 Claude Code 或 Codex 的话，新开一个对话，贴上这句就好：

> 帮我把 https://github.com/nssy1125-lab/my-type 下载到我的用户文件夹，读里面的 INSTALL.md，帮我装好，再告诉我怎么打开。

它会问你可不可以执行几个命令，看过再允许。要输入密码的时候它会停下来给你自己输入。API key 你自己贴进 App，不用给它。

## 开始之前

- 一台 Apple 芯片的 Mac（M1 或更新）。看法：左上角苹果图标 → 关于本机 → 芯片。
- macOS 14 或更新，3 GB 以上的空间。
- Mac 的开机密码，装工具时会问。
- 一个 Claude API key（第 7 步）。

## 1. 打开终端机

按 ⌘ + 空格，输入 `terminal`，按 Enter。下面每一段都贴到这里，再按 Enter。

**一次贴一段，等它跑完再贴下一段。** 跑完的样子：最下面又出现你的用户名和一个 `%`。

## 2. 装 Apple 的开发工具

```bash
xcode-select --install
```

会跳出一个窗口，按「安装」，等它跑完。如果说已经装过了，直接下一步。

## 3. 装 Homebrew

```bash
brew --version
```

出现版本号就跳到第 4 步。出现 `command not found`，就到 [brew.sh](https://brew.sh) 复制首页那一行，贴上。

- 它会问密码。**打密码时画面不会显示任何字，这是正常的**，打完按 Enter。
- 最后它会写 `Next steps`，下面有两三行以 `echo` 和 `eval` 开头的命令。**把那几行也复制贴上**，不然下一步会说找不到 `brew`。

## 4. 装 uv

```bash
brew install uv
```

uv 负责在你的 Mac 上跑听写模型。

## 5. 下载并安装 MY TYPE

```bash
git clone https://github.com/nssy1125-lab/my-type.git ~/my-type
cd ~/my-type && ./install.sh
```

最后出现「装好了」就完成了。

## 6. 第一次打开

到「应用程序」打开 MY TYPE。选单列（右上角）会多一个图标。

1. 问能不能用麦克风：按「允许」。
2. 到「系统设置 › 隐私与安全性 › 辅助功能」，把 MY TYPE 打开。没有这个，它没办法把字打进别的 App。
3. 第一次会下载语音模型（约 1.6 GB），MY TYPE 的窗口会写「听写正在载入…」，等它消失。

## 7. 填 Claude API key

整理、翻译和提问要用 Claude，按用量付费。

1. 到 [platform.claude.com](https://platform.claude.com/settings/keys) 登录，先在 Billing 加一点额度，再按 Create Key。
2. 复制 key（`sk-ant-` 开头），贴到 MY TYPE 的「设置 › 账户」，按「存起来」。
3. 出现「可以」就好了。

key 只存在这台 Mac 的钥匙圈，不要贴到聊天、文件或任何网站。

## 8. 试一下

打开备忘录，按住 Left Ctrl，讲一句话，放开。

## 更新

在选单列的图标按「结束 MY TYPE」，再：

```bash
cd ~/my-type && git pull && ./install.sh
```

**每次重装后**，到「辅助功能」把 MY TYPE 关掉再打开一次，打开时钥匙圈也可能再问一次，按「始终允许」。

想省掉这一步：打开「钥匙串访问」→ 选单「钥匙串访问 › 证书助理 › 创建证书」，名称写 `MY TYPE Local`，身份类型「自签名根证书」，证书类型「代码签名」。之后 `install.sh` 会用它签名，重装也认得。

## 卡住了

| 看到 | 做什么 |
| --- | --- |
| `MY TYPE 要 Apple 芯片的 Mac` | Intel 的 Mac 跑不了听写模型。 |
| `还没有 Swift` | 回到第 2 步。 |
| 窗口写「没有 uv」 | 回到第 4 步，再重开 MY TYPE。 |
| 讲完没打出字 | 检查第 6 步的辅助功能；或到「历史记录」把那一条复制出来。 |
| 「API key 不对」「额度用完了」 | 回到第 7 步。 |
