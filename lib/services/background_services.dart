// workmanager
import 'dart:async';
import 'dart:convert';

import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
// ↓ 追加：直近送信したカテゴリを保存・参照するため
import 'package:shared_preferences/shared_preferences.dart' as sp;

import '../network/url.dart';
import '../user/shared_preferences.dart'; // ← 既存の getUserData() 用

/*
Future<String?> getAttendanceStatus() async {
  try {
    String? firebaseUserId = await getUserData();
    if (firebaseUserId == null) return null;

    final uri = Uri.parse('${httpUrl}users/$firebaseUserId');
    final response = await http.get(uri);

    if (response.statusCode == 200) {
      final decoded = utf8.decode(response.bodyBytes);
      final Map<String, dynamic> data = json.decode(decoded);
      return data['status']; // "帰宅" など
    } else {
      print('出席ステータス取得失敗: ${response.statusCode}');
    }
  } catch (e) {
    print('出席ステータス取得中にエラー: $e');
  }
  return null;
}
*/

Future<Position?> getCurrentLocation() async {
  LocationPermission permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied) {
      print('位置情報の権限が拒否されました。');
      return null;
    }
  }
  if (permission == LocationPermission.deniedForever) {
    print('位置情報の権限が永久に拒否されています。');
    return null;
  }

  return Geolocator.getCurrentPosition(
    desiredAccuracy: LocationAccuracy.high,
  );
}

double distanceInMeters(Position target, LatLng center) {
  return Geolocator.distanceBetween(
    center.latitude,
    center.longitude,
    target.latitude,
    target.longitude,
  );
}

String _checkDistance(Position position) {
  const center = LatLng(34.77513, 135.51208);
  const mealCenter = LatLng(34.77441, 135.51176);
  const libraryCenter = LatLng(34.77496, 135.51013);
  const forthCenter = LatLng(34.77358, 135.51256);
  const labCenter = LatLng(34.77456, 135.51286);
  const stationCenter = LatLng(34.77094, 135.50615);

  final centerDistance = distanceInMeters(position, center);
  final mealDistance = distanceInMeters(position, mealCenter);
  final libraryDistance = distanceInMeters(position, libraryCenter);
  final forthDistance = distanceInMeters(position, forthCenter);
  final labDistance = distanceInMeters(position, labCenter);
  final stationDistance = distanceInMeters(position, stationCenter);

  if (stationDistance <= 150) return '関大前駅周辺';
  if (labDistance <= 25) return '研究室内';
  if (forthDistance <= 150) return '第４学舎周辺';
  if (libraryDistance <= 40) return '図書館周辺';
  if (mealDistance <= 30) return '凛風館周辺';
  if (centerDistance <= 600) return 'キャンパス内';
  return 'キャンパス外';
}

// 直近送信したカテゴリの保存/取得
Future<String?> _loadLastPostedCategory() async {
  final prefs = await sp.SharedPreferences.getInstance();
  return prefs.getString('last_now_location');
}

Future<void> _saveLastPostedCategory(String category) async {
  final prefs = await sp.SharedPreferences.getInstance();
  await prefs.setString('last_now_location', category);
}

/// GPS 判定結果（カテゴリ）が **前回と違うときにだけ** API を送信
Future<void> postLocation() async {
  try {
    final position = await getCurrentLocation();
    final newCategory =
    position == null ? 'キャンパス外' : _checkDistance(position);

    /*
    // 直近送信済みカテゴリを参照
    final lastCategory = await _loadLastPostedCategory();

    // 同じカテゴリなら送信スキップ
    if (lastCategory == newCategory) {
      print('⏭ 位置カテゴリ変化なし → 送信スキップ（$newCategory）');
      return;
    }
    */

    final firebaseUserId = await getUserData();
    if (firebaseUserId == null) {
      print('ユーザーIDが取得できませんでした。');
      return;
    }

    final uri =
    Uri.parse('${httpUrl}update_user_location/$firebaseUserId');
    final headers = {'Content-Type': 'application/json'};
    final body = json.encode({'now_location': newCategory});

    final response = await http.patch(uri, headers: headers, body: body);
    //print('📨 status: ${response.statusCode}');
    //print('📨 body: ${utf8.decode(response.bodyBytes)}');

    // 成功時のみ最新カテゴリを保存（200/204 など想定）
    if (response.statusCode >= 200 && response.statusCode < 300) {
      await _saveLastPostedCategory(newCategory);
      print('✅ last_now_location を更新 → $newCategory');
    } else {
      print('⚠️ サーバ更新に失敗（カテゴリ保存は見送り）');
    }
  } catch (e) {
    print('❌ Error while fetching location: $e');
  }
}
