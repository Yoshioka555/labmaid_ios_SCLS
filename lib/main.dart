// lib/main.dart
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import 'package:permission_handler/permission_handler.dart';
import 'package:workmanager/workmanager.dart';
import 'package:background_task/background_task.dart';

import 'firebase_options.dart';
import 'header_footer_drawer/footer.dart';
import 'login/login_page.dart';

// あなたの既存処理（位置を取得してサーバにPOSTする）
import 'package:labmaid/services/background_services.dart';

// -------- Workmanager (Android) 用コールバック --------
const _wmUniqueId = 'wm_postlocation_unique';
const _wmTaskName  = 'wm_postlocation_task';

@pragma('vm:entry-point')
void _wmDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      await postLocation(); // ★ 15分おきタスクで実行
      return true;
    } catch (e, st) {
      debugPrint('WM error: $e\n$st');
      return false;
    }
  });
}

// -------- background_task（iOS/Android）用バックグラウンドハンドラ --------
// OS側のロケーションイベントで呼ばれるだけ（距離計算などはしない）
@pragma('vm:entry-point')
void backgroundHandler(Location data) {
  // BG isolate なので async は Future() でラップ
  Future(() async {
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      await postLocation(); // ★ 移動イベントで実行
    } catch (e, st) {
      // 失敗しても次で再トライされるのでログだけ
      debugPrint('BG background_task error: $e\n$st');
    }
  });
}

// -------- FCM BG ハンドラ（警告抑止用の no-op） --------
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage _) async {}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // FCM BG ハンドラは先に登録（警告抑止）
  FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

  // 前景用 Firebase
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // === background_task: コールバック登録（iOS/Android共通） ===
  await BackgroundTask.instance.setBackgroundHandler(backgroundHandler);

  // === Android: Workmanager 初期化 & 15分おき登録 ===
  if (Platform.isAndroid) {
    await Workmanager().initialize(_wmDispatcher, isInDebugMode: kDebugMode);
    await Workmanager().cancelByUniqueName(_wmUniqueId);
    await Workmanager().registerPeriodicTask(
      _wmUniqueId,
      _wmTaskName,
      frequency: const Duration(minutes: 15),            // 最短
      constraints: Constraints(
        networkType: NetworkType.connected,              // ネット接続時のみ
      ),
    );
  }

  runApp(const MyApp());

  // アプリ起動直後：権限取得と background_task 起動、+ 初回ポスト
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    await _ensurePermissions();

    // Android 13+ の通知権限（ForegroundServiceの通知表示用）
    if (Platform.isAndroid) {
      await Permission.notification.request();
      // ForegroundService通知の文言（任意）
      await BackgroundTask.instance.setAndroidNotification(
        title: 'Location tracking',
        message: 'Running background location',
      );
    }

    // ── 背景監視開始（タスクキルでも動かしたいなら true）──
    await BackgroundTask.instance.start(
      isEnabledEvenIfKilled: true, // iOS: Always許可が必要
    );

    // 起動時に一度だけ即POST（任意）
    try {
      await postLocation();
      debugPrint('▶️ Foreground postLocation completed');
    } catch (e, st) {
      debugPrint('⚠️ Foreground postLocation error: $e\n$st');
    }
  });
}

Future<void> _ensurePermissions() async {
  // 位置情報（使用中）
  var when = await Permission.locationWhenInUse.status;
  if (!when.isGranted) {
    when = await Permission.locationWhenInUse.request();
    if (!when.isGranted) {
      debugPrint('🛑 locationWhenInUse denied');
      return;
    }
  }
  // 位置情報（常に）— iOSで「タスク切りでも動作」させるなら必須
  var always = await Permission.locationAlways.status;
  if (!always.isGranted) {
    always = await Permission.locationAlways.request();
  }
  debugPrint('📍 locationAlways: ${always.name}');
}

// ───────────────────────────────────────────────────────────
// ここから：復帰のたびに postLocation を実行するラッパー
// ───────────────────────────────────────────────────────────
class _AppLifecycleHook extends StatefulWidget {
  const _AppLifecycleHook({required this.child, super.key});
  final Widget child;
  @override
  State<_AppLifecycleHook> createState() => _AppLifecycleHookState();
}

class _AppLifecycleHookState extends State<_AppLifecycleHook>
    with WidgetsBindingObserver {
  bool _posting = false; // 二重起動ガード（任意）

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (_posting) return;
      _posting = true;
      postLocation().catchError((e, st) {
        debugPrint('postLocation on resume error: $e\n$st');
      }).whenComplete(() {
        _posting = false;
        debugPrint('▶️ postLocation on resume');
      });
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('ja')],
      locale: const Locale('ja'),
      debugShowCheckedModeBanner: false,
      home: _AppLifecycleHook( // ← ここで包むだけ！
        child: StreamBuilder<User?>(
          stream: FirebaseAuth.instance.authStateChanges(),
          builder: (context, s) {
            if (s.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (s.hasData) return const Footer(pageNumber: 0);
            return const LoginPage();
          },
        ),
      ),
    );
  }
}
