# 云听 · CloudTone

面向 iOS / iPadOS 27 的第三方网易云音乐客户端。采用 SwiftUI、Observation、AVPlayer 和 MediaPlayer，无第三方依赖。中文界面支持浅色和深色模式。

## 运行

1. 在 Mac 上使用包含 iOS 27 SDK 的 Xcode 打开 `CloudTone.xcodeproj`。选择 CloudTone 和 iOS 27 模拟器，按 ⌘R。
2. 安装到真机时，在 Signing & Capabilities 中选择自己的 Team，并将示例 Bundle Identifier `com.example.CloudTone` 换成唯一值。
3. 首次启动默认直连网易云音乐。发现页可下拉刷新。点击歌曲开始播放，点击底部歌曲名展开播放器。在歌词页点击带时间标记的行可以跳转。播放模式按钮在顺序、列表循环和单曲循环之间切换。随机播放会重排当前列表。

在装有对应 SDK 的 Mac 上也可运行以下命令检查构建。

```sh
xcodebuild -project CloudTone.xcodeproj -scheme CloudTone \
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

## 服务与权限

默认地址为 `https://music.163.com/api`，使用网页端接口。这些接口可能变更、限流或受地区限制，没有官方开放平台的稳定性保证。客户端不含账号登录、会员授权或云端收藏同步。收藏、最近播放和服务地址保存在本机 UserDefaults 中。

如已有受信任的 NeteaseCloudMusicApi 兼容服务，可在发现或资料库右上角的设置中填入 HTTPS 根地址。留空恢复默认。保存自定义地址前会测试歌单接口，其他接口仍需服务端支持。不要在地址中加入凭据。搜索词、分类和歌曲或歌单 ID 会发送给所选服务，封面和音频由服务指定的 HTTPS 地址提供。

| 功能 | 默认接口 | 兼容服务 |
| --- | --- | --- |
| 分类歌单 | /playlist/list | /top/playlist |
| 榜单与歌单曲目 | /v6/playlist/detail | /playlist/detail |
| 单曲搜索 | /search/get、/song/detail | /cloudsearch |
| 播放地址 | /song/enhance/player/url | /song/url |
| 同步歌词 | /song/lyric | /lyric |

搜索返回前 40 条单曲。歌单展示接口实际返回的曲目，可能少于完整曲目数。热歌榜使用歌单 ID 3778678。播放器只接受匹配歌曲 ID、状态码 200、有有效地址且无试听限制的响应。未授权、仅限试听或地址为空时会显示提示。仅使用有权访问和播放的内容。

## 验证

在工程目录执行以下命令可离线测试目录解析、地址校验、权限判断、LRC 解析和播放队列。测试文件不属于应用目标。

```sh
swiftc CloudTone/Catalog.swift CloudTone/Queue.swift Tests/CoreTests.swift -o /tmp/cloudtone-core
/tmp/cloudtone-core
```

本次在 Linux 上完成了全部 Swift 源码的语法解析和上述核心测试，并用公开元数据验证歌单、榜单、搜索和单曲详情解码。未使用 Apple SDK 构建，未验证流媒体播放或歌词服务。

真机验收时，建议使用有权播放的曲目检查以下行为。

- 搜索中文、空格和加号，快速连续输入时只展示最后一次结果。
- 快速切歌、暂停、拖动进度，展开和收起播放页，核对迷你播放器与队列状态。
- 检查歌词自动滚动和点击跳转、耳机断开暂停、锁屏控制、后台连续播放与 AirPlay。
- 切换深浅色、横屏和大字号。重新启动后检查本地收藏和最近播放。
- 测试网络中断、无播放权限和错误服务地址的提示及恢复。

对外分发前，请核对接口使用许可、曲目与封面等内容授权、应用名称和实际服务的数据收集情况，并补齐对应隐私披露。

## GitHub Actions 未签名 IPA

把工程目录内的文件（含隐藏目录 `.github`）放到私有仓库根目录。在默认分支的 Actions 页面选择 CloudTone unsigned IPA → Run workflow。推送相关文件到名为 `cloudtone-build` 或 `cloudtone-build-*` 的分支也会触发。运行将使用 macOS 计费额度，产物保留 7 天。无需为本工作流提供签名证书或 Apple ID。

工作流优先选择已安装的稳定版 Xcode 27。如果运行器只有 Xcode 26.1 或更新的 26.x 版本，本次构建将最低部署版本覆盖为 26.1，可在 iOS 27 上测试，不代表已通过原生 iOS 27 SDK 验证。工程内的最低版本仍为 27.0。实际 SDK 和部署版本见运行摘要。

成功后在该次运行的 Artifacts 下载 CloudTone-unsigned，解压外层 ZIP 得到 CloudTone-unsigned.ipa 和 SHA-256 校验文件。请在自己的签名工具中导入 IPA，使用自己有权使用的证书及与设备匹配的描述文件签名安装。不要将签名文件、密码或访问令牌上传到仓库。
