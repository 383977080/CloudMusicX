<p align="center">
  <img src="CloudTone/Assets.xcassets/Brand.imageset/Brand.svg" width="88" height="88" alt="CloudMusicX 应用图标">
</p>

<h1 align="center">CloudMusicX</h1>

<p align="center">用原生 SwiftUI 构建的第三方网易云音乐客户端，专注于流畅的播放和逐字歌词体验。</p>
<p align="center"><strong>iOS 27</strong> · SwiftUI · AVPlayer · 无第三方运行时依赖</p>
<p align="center"><a href="https://github.com/FFFFNP/CloudMusicX/releases/latest">下载最新版本</a> · <a href="BUILD.md">构建与测试</a> · <a href="https://github.com/FFFFNP/CloudMusicX/issues">反馈问题</a></p>

从「每日推荐」挑一首歌，点开迷你播放器，就能在专辑封面、逐字歌词和播放队列之间切换。想重听某一句，轻点那行歌词即可。收起播放器后，你可以继续浏览歌单，再次展开时会回到刚才的页面。

## 功能一览

| 页面 | 可以做什么 |
| --- | --- |
| **发现** | 浏览每日推荐、雷达歌单和最近常听。从正在听的歌出发，用「相似歌曲」找新歌，用「相似阵容」发现艺人。 |
| **私信** | 登录后查看会话与历史消息，发送文字回复。 |
| **我的** | 查看喜欢的音乐、自建歌单和收藏歌单，调整曲目排序。「最近添加」按最近喜欢的时间从新到旧展示专辑，点封面即可打开整张专辑。 |
| **搜索** | 搜索歌曲，查看网易云热搜，或按华语、摇滚、爵士等类别浏览歌单。 |

### 播放与歌词

- **迷你播放器**　上滑浏览时，iOS 将播放条收至当前标签和搜索按钮之间。点封面展开全屏，长按打开播放菜单。
- **逐字歌词**　歌词和进度条共用 AVPlayer 的播放时间。优先读取网易云 YRC 的逐字时间戳。只有 LRC 时，按相邻行的时间估算字级进度，精度会有所不同。
- **歌词阅读**　歌词页静置 3 秒后自动隐藏播放控件，点空白处即可恢复。启用旁白时控件保持可见。你可以在设置里预览和调整歌词字号。
- **播放队列**　支持下一首播放、随机播放、列表循环和单曲循环。重新打开应用时会恢复上次的队列和进度，点播放即可继续。
- **音频输出**　支持后台播放、锁屏控制和 AirPlay。可在设置中选择音质，下一次载入歌曲时生效。

## 安装与运行

### 在 iPhone 上安装

1. 打开 [GitHub Releases](https://github.com/FFFFNP/CloudMusicX/releases)，在 **Assets** 中下载以 `-unsigned.ipa` 结尾的安装包。旁边的 `.sha256` 文件可用于校验下载内容。
2. 使用自己的签名工具和有效签名凭据为 IPA 签名，再安装到 iOS 27 设备上。**未签名的 IPA 无法直接安装。**

安装测试版的用户请注意，首个公开发行版使用版本号 `1.0.0`（构建号 `20`）。如果签名工具提示版本号低于之前的 `1.18`，请先备份本地数据，避免卸载时丢失访客收藏和播放历史。

### 使用 Xcode

工程和构建脚本沿用了早期名称 `CloudTone`。使用 Xcode 27 打开 [CloudTone.xcodeproj](CloudTone.xcodeproj)，选择 `CloudTone` 方案和 iOS 27 模拟器，按 `⌘R` 运行。安装到真机时，在 **Signing & Capabilities** 中选择自己的开发团队，并修改 Bundle Identifier。

在项目根目录执行以下命令，可运行核心测试并生成未签名的真机安装包。

```bash
bash scripts/unsigned-ipa.sh
```

输出文件位于 `build/`。没有 Mac 时，也可以 Fork 仓库，启用 GitHub Actions，在自己的仓库运行 [未签名 IPA 构建工作流](.github/workflows/unsigned-ipa.yml)，从 **Artifacts** 下载 `CloudTone-unsigned`。

## 账号与隐私

在「发现」或「我的」点右上角头像，选择「登录网易云音乐」。可以使用官方网页登录，也可以选择「直接扫码」，在网易云音乐官方 App 中确认登录。

- 若出现安全验证提示（8821），请在网易云官方页面完成验证，再点「继续登录」。登录二维码仅供本人使用，请勿分享。
- 登录会话保存在设备钥匙串中。若签名不支持钥匙串访问，登录状态只能维持到本次运行结束。退出登录会清除本机会话，保留本地播放历史。
- 访客收藏保存在本机。登录后，喜欢与取消喜欢会同步到网易云账号。歌曲能否播放以及实际音质取决于曲源、地区和账号权限。
- 私信功能通过网易云接口读取会话和消息。点「发送」才会提交回复。反馈问题时，请隐去账号、二维码、Cookie 和私信内容。

## 参考项目与致谢

界面布局和交互参考了 Apple Music。感谢以下项目提供的设计思路、技术资料和图标素材。

| 项目 | 参考内容 |
| --- | --- |
| [MeloX](https://github.com/youshen2/MeloX) | 迷你播放器与全屏播放页之间的缩放转场、歌词逐行跟随动效 |
| [BetterLyrics](https://github.com/jayfunc/BetterLyrics) | 歌词逐字高亮和长音的视觉表现 |
| [Lyricify Lyrics Helper](https://github.com/WXRIW/Lyricify-Lyrics-Helper) 及 [Swift 版本](https://github.com/WXRIW/Lyricify-Lyrics-Helper-Swift) | 网易云 YRC 格式、音节时间戳和署名行解析 |
| [Apple Music Like Lyrics](https://github.com/amll-dev/applemusic-like-lyrics) | 连续播放和拖动进度时的歌词同步 |
| [LyricsKit](https://github.com/ddddxxx/LyricsKit) | 歌词时间偏移和当前行定位 |
| [Simple Icons](https://github.com/simple-icons/simple-icons) | 应用图标中的网易云音乐标志轮廓，项目在此基础上调整了颜色和材质 |

## 使用与授权

本仓库目前未指定开源许可证。公开源码不代表授予任意修改、再分发或商用的许可。上游项目的许可条款以各自仓库为准。

CloudMusicX 是独立开发的第三方客户端，与网易云音乐及 Apple 无官方关联。音乐、歌词、封面和商标归各自权利人所有。请仅访问和播放你有权使用的内容。
