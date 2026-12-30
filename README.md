# 豆豆工坊 (BeadStudio)

一款基于原生 **SwiftUI + CoreGraphics / Canvas** 打造的苹果跨平台（**macOS / iOS / iPadOS**）拼豆模拟创作、图片智能转图纸、带色号防串行跟拼与 Steam 风格作品库应用。

---

## 直接下载安装（`.dmg` & `.ipa`）

前往本仓库右侧 **[Releases](../../releases)** 页面下载对应安装包：

| 平台 | 安装包 | 说明 |
| :--- | :--- | :--- |
| **macOS (Apple Silicon / M系列)** | `BeadStudio-macOS.dmg` | 下载双击打开，将 **`豆豆工坊.app`** 拖入 `Applications` 文件夹即可使用。 |
| **iOS / iPadOS (iPhone / iPad)** | `BeadStudio-iOS-unsigned.ipa` | 无签名侧载包，可通过 AltStore / Sideloadly / 爱思助手等工具签名安装。 |

> **macOS 首次打开提示“无法验证开发者”？**
> 由于这是开源未公证应用，首次打开若被拦截，在 **系统设置 → 隐私与安全性** 底部点击 **「仍要打开」**，或在终端执行：
> ```bash
> xattr -cr /Applications/豆豆工坊.app
> ```

> **iOS / iPadOS `.ipa` 安装方式（无需付费开发者账号）**
> 1. 下载 `BeadStudio-iOS-unsigned.ipa`；
> 2. 使用 **Sideloadly** 或 **AltStore**（输入免费个人 Apple ID）拖入该 `.ipa` 一键签名安装到 iPhone / iPad；
> 3. 首次打开在手机 **设置 → 通用 → VPN 与设备管理** 中信任自己的 Apple ID 即可。（也可直接用 Xcode 打开 `BeadStudio.xcodeproj` 连接真机按 `⌘R` 编译安装。）

---

## 核心功能

### 1. 模拟拼豆（沉浸式虚拟手作）
- **① 钉板铺豆**：仿真亚克力圆钉板与立体空心塑料圆珠；支持连续铺豆笔、夹豆镊、油漆桶填充、直线/矩形框、吸色器、左右/上下/四向镜像对称、60 步撤销重做。
- **② 垫底搨着拼**：可将「图片转拼豆」的色块或原图直接垫在透明钉板正下方，配套专属「底图豆盒」实时统计剩余待拼颗数；**点击下方色号即可纯净高亮上方所有同色格子**（无文字干扰）。
- **③ 双指缩放拖拽**：iOS/iPadOS 任意工具下支持双指同时焦点放大缩小（最高 5.5x）与拖拽平移，内置双指落下防误触保护。
- **④ 电熨斗熨烫成型**：盖上半透明烘焙助烫纸，手持虚拟电熨斗画圈局部加热融合（0% 圆孔生豆 → 56% 微融留小孔 → 100% 完全无孔融合），支持一键脱板预览与导出成品图到相册。

### 2. 现实拼豆工具（桌面真豆实战）
- **图片转拼豆**：支持相册或本地导入照片，基于 **CIELAB 人眼感知色差** 匹配 **Mard（88色）/ Perler（48色）** 色卡；支持限制色号上限（8/12/16/24色）、自动抠白底与渐变抖动。
- **带色号拼豆图 & 防串行跟拼器**：扁平高对比色号图、四周行列坐标尺、`29×29` 拼板红虚线；开启 **防串行行导轨** 自动生成该行从左到右连续同色颗数口诀，支持单色全图高亮与点格打钩记录进度。
- **备料单与高清导出**：自动统计各色所需颗数、所需标准大板拼接块数与 5mm/2.6mm 实物厘米尺寸；纯 **CoreGraphics** 引擎零白缝高清导出 **带色号施工图** 与 **1:1 复刻 App 内 100% 熨烫高光质感的成品海报**，支持一键无损直存系统相册。

### 3. 我的拼豆库（Steam 风格作品库）
- 支持多作品永久独立本地保存（不再覆盖单张画板），重启不丢失。
- **iPad / Mac**：Steam 经典左右分栏（搜索、分类筛选、深色大海报横幅详情页与绿色 `▶ 继续拼豆` 主按钮）。
- **iPhone**：双列海报封面墙，支持收藏星标、重命名、复制副本、删除及官方模板一键入库。

---

## 本地开发与自动发布

### 使用 Xcode 编译运行
双击打开 `BeadStudio.xcodeproj`，选择 Mac / iPhone / iPad 目标按 `⌘R`。

### 本地一键生成 `.dmg` 与 `.ipa`
```bash
zsh scripts/package_releases.sh
```
生成的文件位于 `releases/` 目录。

### GitHub Actions 自动构建发版
本仓库已内置 [`.github/workflows/release.yml`](.github/workflows/release.yml)。每次推送 `v*` 标签（例如 `git tag v1.0.0 && git push --tags`），GitHub Actions 会自动在云端构建 `BeadStudio-macOS.dmg` 和 `BeadStudio-iOS-unsigned.ipa` 并发布到 GitHub Releases。

---

## License
[MIT License](LICENSE)
