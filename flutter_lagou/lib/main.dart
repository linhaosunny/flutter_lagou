import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart'
    show
        DiagnosticsNode,
        DiagnosticsStackTrace,
        FlutterError,
        FlutterErrorDetails,
        debugPrintSynchronously,
        kDebugMode;
import 'package:flutter_lagou/widgets/guide_page.dart';
import 'package:flutter_lagou/main_page.dart';
import 'package:flutter_lagou/page_routes.dart';

import 'dart:io';
import 'package:flutter/services.dart';

void main() {
  _installOhosDebugErrorReporter();
  runApp(MyApp());

  if (Platform.isAndroid) {
    SystemUiOverlayStyle systemUiOverlayStyle = SystemUiOverlayStyle(statusBarColor: Colors.transparent);
    SystemChrome.setSystemUIOverlayStyle(systemUiOverlayStyle);
  }
}

/// 鸿蒙 debug 模式专用：替换 Flutter 默认的错误展示。
///
/// Flutter 默认的错误展示（FlutterError.presentError / dumpErrorToConsole）会用正则
/// 逐行解析堆栈（foundation/stack_frame.dart）。鸿蒙上 Dart 所在线程的可用栈很小，
/// 栈本就所剩无几时这个正则也会溢出，抛 FormatException: Stack overflow 把真实错误
/// 掩盖成红屏。这里改为只打印异常、上下文和原始堆栈文本（不走正则）；红屏只显示异常摘要。
void _installOhosDebugErrorReporter() {
  if (!kDebugMode || Platform.operatingSystem != 'ohos') {
    return;
  }

  FlutterError.onError = (FlutterErrorDetails details) {
    debugPrintSynchronously('[ohos-debug] ═══ FlutterError ═══');
    debugPrintSynchronously('[ohos-debug] exception: ${details.exceptionAsString()}');
    if (details.library != null) {
      debugPrintSynchronously('[ohos-debug] library: ${details.library}');
    }
    if (details.context != null) {
      debugPrintSynchronously('[ohos-debug] context: ${details.context}');
    }
    for (final DiagnosticsNode info in details.informationCollector?.call() ?? const <DiagnosticsNode>[]) {
      // DiagnosticsStackTrace 的 toString 会触发同一个正则，跳过（堆栈在下面原样打印）
      if (info is DiagnosticsStackTrace) {
        continue;
      }
      debugPrintSynchronously('[ohos-debug] info: $info');
    }
    debugPrintSynchronously('[ohos-debug] stack:\n${details.stack}');
  };

  ErrorWidget.builder = (FlutterErrorDetails details) => ErrorWidget(details.exception);
}

class MyApp extends StatelessWidget {
  // This widget is the root of your application.
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '拉勾',
      theme: ThemeData(
        primaryIconTheme: const IconThemeData(color: Colors.white),
        brightness: Brightness.light,
        primaryColor: new Color.fromARGB(255, 15, 185, 125),
      ),
      home: GuidePage(),
      routes: PageRoutes.getRoutes(),
    );
  }
}
