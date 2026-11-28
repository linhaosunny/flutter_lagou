# AGENTS.md

高仿拉勾 App（拉勾招聘 v7.7.0 的 Flutter 高仿版）——UI 展示/练手项目，支持 iOS + Android。界面文案与代码注释均为中文。

## 目录结构 —— 仓库根目录不是 Flutter 工程

- `flutter_lagou/` —— 真正的 Flutter 工程在内层同名目录里。**所有 flutter 命令必须在该目录下执行。** `package:flutter_lagou/...` 的导入对应 `flutter_lagou/lib/`。
- `tu/` —— 仅 README 使用的截图，代码从不引用。
- Flutter SDK：`~/development/flutter`，**3.50.1 stable / Dart 3.14.0**（2026-11-28 用国内镜像 release 包替换升级；旧 3.29.0 备份在 `~/development/flutter-3.29.0.bak`，确认无误后可删）。`~/.zshrc` 已配置 PATH 及 `FLUTTER_STORAGE_BASE_URL` / `PUB_HOSTED_URL` 国内镜像；非交互式 shell 里 PATH 可能缺失，需自行 export。
- 已知现象：flutter 工具的版本检查会尝试 `git fetch` github.com，网络不通时首次命令会卡约 75 秒后降级继续（有节流，非每条命令都卡），属正常现象。

## 常用命令

```sh
cd flutter_lagou
flutter pub get
flutter analyze
flutter test          # 注意：test/widget_test.dart 是模板自带的计数器旧测试，必然失败，不代表回归
flutter run           # iOS / Android
```

- `flutter analyze` 基线（3.50.1）：**0 error**，约 120+ warning / 1300+ info，全是存量风格债（`unnecessary_new`、`dead_null_aware_expression`、`window`/`MediaQueryData.fromWindow` 废弃等）。改代码以"不新增 error"为底线。
- iOS 构建已验证：`flutter build ios --debug --no-codesign` 通过。Android 需 SDK 36（已装，licenses 已接受）。
- Flutter 3.47 起 `package:flutter/material.dart` 标记废弃（建议迁移 `package:material_ui`），本项目暂只产生 info 级提示，未迁移。

没有 CI，也没有自定义脚本。pubspec.yaml 里配置了 `flutter_launcher_icons`（`flutter_icons:` 块）。

## 数据层 —— 没有真实后端

`lib/app/request.dart` 是唯一的网络入口。`RequestType.sourceType` 硬编码为 `RequestType.local`，因此 `Request.get/post(action:)` 会通过 `rootBundle` 加载 `mock/<action>.json` 并返回 `responseJson['data']`（mock JSON 必须用顶层 `data` 键包裹数据）。切换为 `RequestType.server` 后走 dio 请求 `https://gate.lagou.com` —— 那是拉勾真实接口，实际已不可用。所有页面均按 mock 驱动看待；新增功能需要在 `mock/` 下新增 JSON 文件（该目录已列入资源清单）。

## 架构

- 入口：`lib/main.dart` → `GuidePage`（启动页/新特性流程）→ `main_page.dart` 底部 Tab（首页/公司/消息/言职/我）。命名路由统一注册在 `lib/page_routes.dart` 的 `PageRoutes.getRoutes()`。
- 每个 Tab 模块对应 `lib/widgets/<module>/`：`home`、`company`、`message`、`speech`（言职）、`mine`，另有 `banner`、`guide`、`newfeatures`、`utility`。每个模块都有 `<module>_public.dart` 桶文件（`library` + `export`，Dart 1 风格）——页面通过桶文件导入（如 `import 'package:flutter_lagou/widgets/home/home_public.dart'`），模块内新增文件也要加入对应桶文件。
- Model：共享的放 `lib/widgets/model/`，模块私有的放 `<module>/models/`。
- `lib/public.dart` 再导出应用级工具（`Request`、`Screen`、`resource.dart` 里的全局占位图）。
- `lib/common/` 是小工具（按钮、指示器、字符串工具等）。

## 约定与坑

- 主题色是拉勾绿 `Color.fromARGB(255, 15, 185, 125)` —— 在 `main.dart` 中硬编码，并以 `themeColor` 构造参数层层传递。不要引入其他配色。
- 代码是老式写法（`new Tab(...)`、空安全之前的习惯）迁移到 Dart 3 空安全（SDK `>=3.0.0 <3.12.0`）的混合体。跟随周边风格，不要大规模重构。
- 图片放在 `images/<module>/` 下，pubspec.yaml 按**目录**名列资源 —— 新图片应放进已列出的目录，否则需把新目录加进 `flutter: assets:` 列表。
- `analysis_options.yaml` 用 `flutter_lints`（已在 `dev_dependencies`，^6.0.0）；pubspec 的 Dart 约束为 `^3.14.0`。
- 工作区常有对 `ios/Runner.xcodeproj/project.pbxproj` 和 `Runner.xcscheme` 的未提交本地改动（个人签名/scheme 配置）。不要盲目还原或提交。
- `pubspec.lock` 已被 gitignore。
- 实际上只有移动端：`main.dart` 里有 `Platform.isAndroid`/`isIOS` 判断；`web/`、`macos/`、`linux/`、`windows/` 目录是模板残留，均不受支持。
