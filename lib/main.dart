// lib/main.dart
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart'; // ★ PlatformChannel のために追加s
import 'package:flutter_localizations/flutter_localizations.dart';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'package:permission_handler/permission_handler.dart';

import 'firebase_options.dart';
import 'header_footer_drawer/footer.dart';
import 'login/login_page.dart';

// ===================================================================
// Platform Channel (ネイティブ呼び出し)
// ===================================================================
class LocationService {
  // ★ AppDelegate.swift と同じチャンネル名
  static const _channelName = 'com.yourcompany.app/location';
  static const MethodChannel _channel = MethodChannel(_channelName);

  // ★ ネイティブ（Swift）の監視開始メソッドを呼び出す
  static Future<void> startMonitoring() async {
    try {
      await _channel.invokeMethod('startMonitoring');
      debugPrint('[PlatformChannel] invoked startMonitoring.');
    } on PlatformException catch (e) {
      debugPrint("Failed to start monitoring: '${e.message}'.");
    }
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // （任意）FCM BG ハンドラ
  // FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // Workmanager の初期化は削除

  runApp(const MyApp());

  // 画面構築後に初期化（権限確認 & 監視タスク開始）
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    // ★ iOSの場合、ここで「常に許可」が取れないと監視が開始されない
    bool permissionsGranted = await _ensurePermissions();

    // ★ iOS で「常に許可」が取れた場合のみ、ネイティブの監視を開始
    await LocationService.startMonitoring();
  });
}

// ★ 権限確認（iOSの「常に許可」を必須とするように修正）
Future<bool> _ensurePermissions() async {
  // 位置情報（使用中）
  var when = await Permission.locationWhenInUse.status;
  if (!when.isGranted) {
    when = await Permission.locationWhenInUse.request();
    if (!when.isGranted) {
      debugPrint('🛑 locationWhenInUse denied');
      return false;
    }
  }

  // 位置情報（常に）— iOSで「タスク切りでも動作」させるなら必須
  var always = await Permission.locationAlways.status;
  if (!always.isGranted) {
    debugPrint('Requesting locationAlways...');
    always = await Permission.locationAlways.request();
  }

  debugPrint('📍 locationAlways: ${always.name}');
  return always.isGranted; // 「常に許可」が取れたかどうかの結果を返す
}

// ───────────────────────────────────────────────────────────
// UI はそのまま
// ───────────────────────────────────────────────────────────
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
      home: StreamBuilder<User?>(
        stream: FirebaseAuth.instance.authStateChanges(),
        builder: (context, s) {
          if (s.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (s.hasData) return const Footer(pageNumber: 0);
          return const LoginPage();
        },
      ),
    );
  }
}
