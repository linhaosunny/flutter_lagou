# 鸿蒙 Flutter 开发调试避坑经验

> 记录日期：2026-11-29（2026-11-30 补充真机结论）
> 环境：flutter-ohos `3.44.9+ohos-1.0.0`（Dart 3.12.2）· DevEco Studio 6.1.1（API 24）· 模拟器 Mate 70 Pro（OpenHarmony 6.0.0.47 / API 20）· 真机 HUAWEI Mate 70 Pro 优享版（HarmonyOS 7.0.0.111 / API 26）· Apple Silicon macOS
>
> 文中结论分三类：**实测** = 本机跑出来的；**有出处** = 附文件/链接；**推断** = 未经直接验证。项目专属状态（证书到期日、包名等）见根目录 `AGENTS.md`。

## 1. 核心问题：debug 红屏 `FormatException: Stack overflow`

### 1.1 结论

鸿蒙上 Flutter 默认把 Dart 跑在 App 主线程，而鸿蒙 libc（musl）对主线程只汇报“当前已映射的栈大小”（几百 KB），Dart VM 又直接拿它当栈上限 —— 页面稍深就真实栈溢出。**这不是单一组件的 bug，是三个各自“说得通”的默认行为叠加**；解法是给引擎加启动参数 `--no-enable-merged-platform-ui-thread`，不需要重编引擎。

### 1.2 现象

- debug 模式一启动就整屏红屏，显示 `FormatException: Stack overflow` 加一串正则 `^#(\d+) +(.+) \((.+?):?(\d+){0,1}:?(\d+){0,1}\)$`。
- **红屏显示的不是真凶**：那串正则是 Flutter 错误诊断逐行解析堆栈用的（`foundation/stack_frame.dart:208`）。真实异常是 Dart `Stack Overflow`；栈本来就见底时，解析堆栈的正则也跟着溢出，这个二次异常在 build 的 catch 里再抛，被祖先替换成 `ErrorWidget`，于是红屏上只剩 `FormatException`。
- 同一个 App 在 iOS 模拟器上完全正常（调用栈编号已到 #719），容易误判成业务 bug 或 SDK 与设备版本不匹配。

### 1.3 根因链（均有出处）

| 环节 | 事实 | 出处 |
|---|---|---|
| ① 引擎 | 默认把 UI 线程合并进平台主线程，Dart 因此跑在主线程 | `engine/src/flutter/common/settings.h`（`merged_platform_ui_thread = kEnabled`）；`engine/src/flutter/shell/platform/ohos/ohos_shell_holder.cpp:190-194, 254-258` |
| ② Dart VM | 用 `pthread_getattr_np` 的返回值当栈上限，再扣 128KB 余量（min(栈的 50%, 128KB)） | Dart 3.12.2 `runtime/vm/os_thread.cc:47-53`、`os_thread_linux.cc:178-196`、`os_thread.h:121, 237-238, 277-279` |
| ③ 鸿蒙 libc | 主线程没有栈记录，于是用 `mremap` 一页页试探“当前已映射多大”并返回，不看 `ulimit -s`；源码里留着 `Todo[#I9Q9K6]` | OpenHarmony `third_party_musl/src/thread/pthread_getattr_np.c` |

### 1.4 实测数据

同一段最简递归（`void recurse() { depth++; recurse(); }`，捕获 `StackOverflowError` 后打印层数）能跑的层数：

| 环境 | 层数 |
|---|---|
| Mac（8MB 主线程，Dart 3.12.2） | 19,459 |
| 鸿蒙模拟器，默认（线程合并） | 739 |
| 鸿蒙模拟器，关闭合并后 | 52,062 |

进程的 `ulimit -s` 是 8MB（`/proc/<pid>/limits` 实测），完全没用上；按层数折算，默认配置下 Dart 实际可用栈只有约 300KB（估计值）。

### 1.5 定位方法（可复用）

1. **别信红屏字样**：debug 下把 `FlutterError.onError` 和 `ErrorWidget.builder` 换成不走堆栈正则的轻量打印（代码见 1.6 第 2 步），真实异常立刻现形 —— 本例是 `Stack Overflow`，且 `stack:` 为空。
2. **量栈**：在 `main()` 里加上面的递归探针，用 `--dart-define` 做开关，和 Mac 对比。
3. **排除系统限制**：`hdc -t <target> shell "cat /proc/<pid>/limits"` 看栈上限，避免误判成“系统栈小”。
4. **干预实验坐实**：加开关后重测，层数从 739 跳到 52,062；线程清单里多出独立 UI 线程：
   ```bash
   hdc -t <target> shell "for t in /proc/<pid>/task/*; do echo \"\$t \$(cat \$t/comm)\"; done"   # 修复后可见 1.ui
   ```
5. **看 Dart 日志**：Dart 的 `print` 会进 hilog，前缀是 `flutter settings log message:`：
   ```bash
   hdc -t <target> shell "hilog -x" | grep -a "ohos-debug\|Stack Overflow"
   ```

### 1.6 修复（不需要重编引擎）

**第 1 步（治本）**：重写 `ohos/entry/src/main/ets/entryability/EntryAbility.ets` 的 `getFlutterShellArgs()`。

```ts
import { FlutterAbility, FlutterEngine, FlutterShellArgs } from '@ohos/flutter_ohos';

getFlutterShellArgs(): FlutterShellArgs {
  const args: FlutterShellArgs = super.getFlutterShellArgs();
  args.add('--no-enable-merged-platform-ui-thread');
  return args;
}
```

Dart 改跑在引擎自建的独立 UI 线程上，栈固定 2MB（`engine/src/flutter/fml/thread.cc:179-181`）。该参数不在嵌入层注册表里，**release 包同样生效**（`FlutterEngineFlags.ets` 的 `filterArgsForRelease`，对注册表外的参数原样放行）。

**第 2 步（让错误可见，建议保留）**：`lib/main.dart`，仅鸿蒙 debug 生效。

```dart
import 'dart:io';

import 'package:flutter/foundation.dart'
    show
        DiagnosticsNode,
        DiagnosticsStackTrace,
        FlutterError,
        FlutterErrorDetails,
        debugPrintSynchronously,
        kDebugMode;

void main() {
  _installOhosDebugErrorReporter();
  runApp(MyApp());
}

void _installOhosDebugErrorReporter() {
  if (!kDebugMode || Platform.operatingSystem != 'ohos') {
    return;
  }

  FlutterError.onError = (FlutterErrorDetails details) {
    debugPrintSynchronously('[ohos-debug] exception: ${details.exceptionAsString()}');
    if (details.context != null) {
      debugPrintSynchronously('[ohos-debug] context: ${details.context}');
    }
    for (final DiagnosticsNode info in details.informationCollector?.call() ?? const <DiagnosticsNode>[]) {
      // DiagnosticsStackTrace 的 toString 会触发同一个正则，跳过
      if (info is DiagnosticsStackTrace) {
        continue;
      }
      debugPrintSynchronously('[ohos-debug] info: $info');
    }
    debugPrintSynchronously('[ohos-debug] stack:\n${details.stack}');
  };

  ErrorWidget.builder = (FlutterErrorDetails details) => ErrorWidget(details.exception);
}
```

### 1.7 边界（务必知道）

- **不是 debug 专属**：机制与构建模式无关，debug 只是最先扛不住；有公开先例是 Release 白屏（见 1.8）。
- **升级 SDK 不解决**：`oh-3.44.9-release` / `oh-3.47.7-preview` / `oh-3.50.0-preview` 三个分支里这一处默认值一字未改。
- **2MB 是硬上限**：嵌套再深（几百层、不用 `ListView.builder` 的超长列表）仍可能溢出；不够时只能压平 widget 树，或改引擎里的栈大小重编。
- **真机（实测，2026-11-30）**：HUAWEI Mate 70 Pro 优享版（API 26）debug 模式带修复运行正常，五个 tab 均无 Stack Overflow、hilog 无崩溃关键字。只验证了“带修复”的状态，没有反向验证“真机去掉修复会不会红屏”；热重启和可用栈大小没在真机上测。
- **未验证**：本工程的 release / profile 表现。
- **两处会丢修复的操作**：对鸿蒙版 SDK 跑 `flutter upgrade`；`flutter create --platforms ohos .` 重新生成 `ohos/`。

### 1.8 版本与社区现状

- 公开先例：[南哪课表 NJU-Class-Shedule-Flutter](https://github.com/WheretoSleepinNJU/NJU-Class-Shedule-Flutter)（Flutter 3.35.8-ohos）README 记录了同一解法，场景正是 Release 白屏。
- Flutter 官方只认了“debug 模式 widget 过多会栈溢出”：[flutter/flutter#85026](https://github.com/flutter/flutter/issues/85026)（仍 Open）。
- [OpenHarmony musl 源码](https://gitee.com/openharmony/third_party_musl/blob/master/src/thread/pthread_getattr_np.c)里的 `Todo[#I9Q9K6]` 说明官方知道主线程栈属性的问题，但未见修复公告；OpenHarmony SIG、Flutter、华为三方均无正式说明（检索渠道有限，不等于没有）。

## 2. 其他踩坑清单

| 坑 | 表现 | 处理 |
|---|---|---|
| flutter-ohos 模板与新 DevEco 不匹配 | hvigor `00303027`、`00306042` | `ohos/hvigor/hvigor-config.json5` 与 `ohos/oh-package.json5` 的 `modelVersion` 改 `"5.0.0"`；`build-profile.json5` 里 SDK 版本用字符串写法 `"6.1.1(24)"` |
| 引擎嵌入层用了更新的系统 API | ArkTS 编译 15 个错（`OhosAutoFillHelper.ets` 的 autoFill API 是按 API 26 写的） | 给嵌入层打补丁（本机留档 `~/development/flutter-ohos-embedding-patch/`） |
| `flutter build hap` 吞掉真实报错 | 只给 `exit code 255` | 到 `ohos/` 下直接跑 `hvigorw --no-daemon assembleHap -p product=default -p buildMode=debug` |
| 环境变量写在同一行 export | `DEVECO_SDK_HOME` 展开为空，报 `00303217` | 依赖 `$TOOL_HOME` 的变量必须分行 `export` |
| 调试证书有效期有限 | SignHap 报 `11013002 ... certificate has expired` | 本机 5 张调试证书（含 2026-11-29 新签发的）从签发到到期都只有 14 天，当前这张 **2026-12-13 到期**，约每两周要重签一次；过期后在 DevEco → File > Project Structure > Signing Configs 重新自动签名；包名与 profile 绑定；调试 profile 本身也只有 14 天有效期（与证书同一天到期） |
| 真机装不上，模拟器却装得上 | 安装报签名 / profile 校验类错误 | **推断，本机未实际触发**：真机要求设备 UDID 在调试 profile 里（模拟器不查）。先用 `hdc shell bm get -u` 取设备 UDID，再用 `openssl cms -verify -noverify -inform DER -in <p7b> -out profile.json` 导出 profile，核对 `debug-info.device-ids`；不在列表就连着真机到 DevEco 重新自动签名。本机这次 profile 里已含该设备（共 5 个 UDID），直接装上 |
| Apple Silicon 上编不出 profile / release | `gen_snapshot` 报 “built with the incorrect architecture” | 鸿蒙版 SDK 只发布了 x86_64 的 `gen_snapshot`，需要安装 Rosetta |
| 自动化点击不生效 | 引导页点不进去 | `uitest uiInput click x y` 用物理像素（模拟器与真机 Mate 70 Pro 优享版都是 1316×2832，坐标通用）；`flutter run --route /home` 可直接跳过引导页 |
| 模拟器自动息屏 | 截屏全黑 | `hdc shell "power-shell timeout -o 6000000"` |

## 3. 参考资料

- flutter-ohos SDK 源码：https://gitcode.com/openharmony-sig/flutter_flutter
- Dart VM 源码（3.12.2）：`runtime/vm/os_thread.cc`、`runtime/vm/os_thread_linux.cc`
- OpenHarmony musl：https://gitee.com/openharmony/third_party_musl
- Flutter issue：https://github.com/flutter/flutter/issues/85026
- 同类先例：https://github.com/WheretoSleepinNJU/NJU-Class-Shedule-Flutter
