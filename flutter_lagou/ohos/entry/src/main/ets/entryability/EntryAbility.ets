import { FlutterAbility, FlutterEngine, FlutterShellArgs } from '@ohos/flutter_ohos';
import { GeneratedPluginRegistrant } from '../plugins/GeneratedPluginRegistrant';

export default class EntryAbility extends FlutterAbility {
  configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    GeneratedPluginRegistrant.registerWith(flutterEngine)
  }

  // 鸿蒙默认把 UI 线程合并进平台主线程，而 Dart VM 的栈上限取自 pthread_getattr_np：
  // musl 对主线程只返回“当前已映射的栈大小”（几百 KB），再扣掉 128KB headroom，
  // 导致 Dart 可用栈仅约 300KB，debug 模式首帧即 Stack Overflow。
  // 关闭合并后 Dart 跑在 fml::Thread 创建的独立 UI 线程上（栈固定 2MB）。
  getFlutterShellArgs(): FlutterShellArgs {
    const args: FlutterShellArgs = super.getFlutterShellArgs();
    args.add('--no-enable-merged-platform-ui-thread');
    return args;
  }
}
