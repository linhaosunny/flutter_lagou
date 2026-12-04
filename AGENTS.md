# AGENTS.md

高仿拉勾 App（拉勾招聘 v7.7.0 的 Flutter 高仿版）——UI 展示/练手项目，支持 iOS + Android。界面文案与代码注释均为中文。

## 目录结构 —— 仓库根目录不是 Flutter 工程

- `flutter_lagou/` —— 真正的 Flutter 工程在内层同名目录里。**所有 flutter 命令必须在该目录下执行。** `package:flutter_lagou/...` 的导入对应 `flutter_lagou/lib/`。
- `tu/` —— 仅 README 使用的截图，代码从不引用。
- Flutter SDK：`~/development/flutter`，**3.50.1 stable / Dart 3.14.0**（2026-11-28 用国内镜像 release 包替换升级；旧 3.29.0 备份在 `~/development/flutter-3.29.0.bak`，确认无误后可删）。`~/.zshrc` 已配置 PATH 及 `FLUTTER_STORAGE_BASE_URL` / `PUB_HOSTED_URL` 国内镜像；非交互式 shell 里 PATH 可能缺失，需自行 export。
- 鸿蒙（HarmonyOS）Flutter SDK：`~/development/flutter-ohos`，**3.44.9+ohos-1.0.0 / Dart 3.12.2**（OpenHarmony SIG fork，2026-11-29 克隆自 gitcode.com/openharmony-sig/flutter_flutter 的 oh-3.44.9-release 分支）。与官方版并存，`~/.zshrc` 提供 `use_flutter_ohos` / `use_flutter` 切换函数（会同步设置 `FLUTTER_GIT_URL`，避免污染官方版）。鸿蒙工具链环境变量（TOOL_HOME / DEVECO_SDK_HOME / ohpm / hvigor / node / JAVA_HOME=DevEco JBR）已写入 `~/.zshrc`。**绝对不要对它跑 `flutter upgrade`**（会破坏 ohos 适配）。
- 鸿蒙构建要点（本项目 `flutter build hap --debug` 已打通，2026-11-29）：
  - `flutter create --platforms ohos .` 生成的 `ohos/` 目录里，`build-profile.json5` 需 `compileSdkVersion/targetSdkVersion: "6.1.1(24)"`（本机 DevEco 6.1.1 = API 24），`compatibleSdkVersion: "5.0.5(17)"`；`hvigor-config.json5` 与 `oh-package.json5` 的 `modelVersion` 已改为 `"5.0.0"`（DevEco 6.1 官方模板口径，与 5.1.0 不一致会报 00303027）。
  - **嵌入层补丁**：flutter_ohos 引擎 har 的 `OhosAutoFillHelper.ets` 按 API 26 写的，API 24 SDK 编译不过 —— 已用影子命名空间补丁修掉（补丁源码留档 `~/development/flutter-ohos-embedding-patch/`，已打进 bin/cache 全部 6 个 `flutter_embedding_*.har` 及项目 oh_modules 活副本）。若 SDK 缓存重下或 `flutter create` 重装依赖，需重新打补丁。
  - 签名已配好（`ohos/build-profile.json5` 的 `signingConfigs.default`，由 DevEco 自动签名写入）：`flutter build hap --debug` 直接产出 `build/ohos/hap/entry-default-signed.hap`。开发者叶子证书 **2026-12-13 到期**（调试证书有效期只有 14 天，本机 5 张实测均如此，约每两周要重签一次），过期后 SignHap 报 `11013002 ... certificate has expired` —— 在 DevEco Studio 打开 `ohos/` → File > Project Structure > Signing Configs 重新勾选 Automatically generate signature（需华为账号）。包名是 `com.demo.flutter.lagou`（`ohos/AppScope/app.json5`，签名 profile 与之绑定，改包名必须重新签名）。
  - **真机运行（2026-11-30 已打通，debug）**：真机用 USB 连接并开启开发者模式后，`hdc list targets` 能看到设备号即可运行：`use_flutter_ohos && flutter run -d <真机设备号> --route /home`（实测 hvigor 约 9 秒、安装约 11 秒；日志、截屏、点击命令与模拟器相同，只是 `hdc -t` 后换成真机设备号）。与模拟器的差别：真机安装要求设备 UDID 在调试 profile 里（profile `.p7b` 的 `debug-info.device-ids`，设备 UDID 用 `hdc shell bm get -u` 查），模拟器不查这一项。本机当前 profile 已包含这台 HUAWEI Mate 70 Pro 优享版（HarmonyOS 7.0.0.111 / API 26，系统 API 高于本机 DevEco 的 API 24，不影响运行）；以后换设备或重签时保持真机连接，DevEco 自动签名会把已连接设备登记进 profile。调试 profile 本身也只有 14 天有效期（与证书同为 2026-12-13 到期）。
- **鸿蒙 Dart 栈上限问题与修复（2026-11-29，两处改动都不要删）**：
  - 现象：debug 模式首帧即整屏红屏。原始异常是 Dart `Stack Overflow`；Flutter 默认上报里解析堆栈的正则此时也溢出，抛 `FormatException: Stack overflow` 把真因盖住。
  - 原因（已核对三处源码）：① 引擎默认把 UI 线程合并进平台主线程（`engine/src/flutter/common/settings.h` 的 `merged_platform_ui_thread = kEnabled`，3.44.9 / 3.47.7-preview / 3.50.0-preview 三个分支一致）；② Dart VM 拿 `pthread_getattr_np` 的返回值当栈上限再扣 128KB headroom（`runtime/vm/os_thread.cc`）；③ 鸿蒙 musl 对主线程不返回 `ulimit -s`，而是用 `mremap` 探测“当前已映射的栈大小”（OpenHarmony `third_party_musl/src/thread/pthread_getattr_np.c`，源码里留着 `Todo[#I9Q9K6]`）。结果 Dart 可用栈仅约 300KB —— 同一段最简递归 Mac 能跑 19,459 层、鸿蒙只有 739 层。与 debug/release 无关、不是版本不匹配、升级 SDK 不解决。
  - 修复 a（治本）：`ohos/entry/src/main/ets/entryability/EntryAbility.ets` 重写 `getFlutterShellArgs()`，追加引擎参数 `--no-enable-merged-platform-ui-thread`，Dart 改跑在 `fml::Thread` 创建的独立 UI 线程（栈固定 2MB，`fml/thread.cc` 写死）；实测递归 739 → 52,062 层。该参数不在嵌入层注册表里，release 包原样放行（`FlutterEngineFlags.filterArgsForRelease`）。
  - 修复 b（让错误可见）：`lib/main.dart` 的 `_installOhosDebugErrorReporter()`，鸿蒙 debug 下把 `FlutterError.onError` / `ErrorWidget.builder` 换成不走堆栈正则的轻量上报，日志前缀 `[ohos-debug]`。
  - `flutter create` 重新生成 `ohos/` 会丢掉修复 a；SDK 缓存重下会丢掉上面的嵌入层补丁。
  - 验证记录（debug）：模拟器（Mate 70 Pro，API 20）与真机（HUAWEI Mate 70 Pro 优享版，HarmonyOS 7.0.0.111 / API 26，2026-11-30）上首页/公司/消息/言职/我 五个 tab 均可进入、无 Stack Overflow；热重启只在模拟器上验证过。真机只验证了“带修复”的状态，没有反向验证“去掉修复会不会红屏”。未验证：release/profile（Apple Silicon 上 AOT 需要 Rosetta，鸿蒙版 SDK 只发布了 x86_64 的 `gen_snapshot`，本机未装）。
  - 2MB 是硬上限，页面嵌套更深仍可能溢出（几百层嵌套、不用 `ListView.builder` 的超长列表）。重量方法：临时在 `main()` 里加最简递归探针（`try { recurse(); } on StackOverflowError` 打印层数，用 `--dart-define` 做开关），修复生效时应 ≥ 5 万层；若掉回几百层，说明修复 a 丢了。
  - 同类公开先例：https://github.com/WheretoSleepinNJU/NJU-Class-Shedule-Flutter（Flutter 3.35.8-ohos，README 记录了同一解法，场景是 Release 白屏）。
- 鸿蒙端存量问题（全平台都有，只记录不修）：mock 数据里的空图片 URL 会触发 `NetworkImage("")` / `AssetImage("")` 上报；mock JSON 解析报 `读取错误：type 'Null' is not a subtype of ...`（公司页榜单内容为空疑似由此引起）；`BottomNavigationBar` 没传 `currentIndex`，底栏文字高亮会错位。
- 已知现象：flutter 工具的版本检查会尝试 `git fetch` github.com，网络不通时首次命令会卡约 75 秒后降级继续（有节流，非每条命令都卡），属正常现象。

## 常用命令

```sh
cd flutter_lagou
flutter pub get
flutter analyze
flutter test          # 注意：test/widget_test.dart 是模板自带的计数器旧测试，必然失败，不代表回归
flutter run           # iOS / Android
# 鸿蒙（需模拟器/真机在线，hdc list targets 能看到设备；use_flutter_ohos 是 ~/.zshrc 里的切换函数）：
use_flutter_ohos && flutter run -d 127.0.0.1:15556 --route /home   # 模拟器；--route /home 跳过启动引导直进首页
use_flutter_ohos && flutter run -d <真机设备号> --route /home        # 真机，设备号见 hdc list targets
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
