// lib/bg_entrypoint.dart
import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:firebase_core/firebase_core.dart';

import 'firebase_options.dart';
import 'package:labmaid/services/background_services.dart';

// ここは “BG専用のDartエントリポイント”
// iOSのハンドラからこの関数を指定して起動します。
@pragma('vm:entry-point')
Future<void> bgTaskMain() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );

    // 必要なら時間帯/曜日ルールも適用（例：平日08:00〜20:00）
    final nowJst = DateTime.now().toUtc().add(const Duration(hours: 9));
    final weekday = nowJst.weekday;
    final isWeekday = weekday >= DateTime.monday && weekday <= DateTime.friday;
    final inHours = nowJst.hour >= 8 && nowJst.hour < 20;

    if (isWeekday && inHours) {
      await postLocation();  // ★ 1回だけ実行して即終わる
    }

  } catch (e, st) {
    // 失敗してもiOS側に完了通知は返す
    // （ログだけ残す）
    // print('bgTaskMain error: $e\n$st');
  } finally {
    // iOSに「終わったよ」を通知 → iOSが setTaskCompleted する
    const ch = MethodChannel('jp.ac.kansaiu.labmaid/bg');
    try { await ch.invokeMethod('done'); } catch (_) {}
  }
}
