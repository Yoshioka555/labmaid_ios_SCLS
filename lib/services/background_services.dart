//旧手法 v1.0
import 'dart:async';
import 'dart:convert';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:network_info_plus/network_info_plus.dart';
import '../network/url.dart';
import '../user/shared_preferences.dart';

/*
int testStep = 0;

DateTime getNow() {
  if (testStep == 0) {
    return DateTime(2025, 6, 17, 19, 59, 50); // 初回
  } else {
    return DateTime(2025, 6, 17, 20, 00); // 2回目以降
  }
}
*/
/*
Future initializeBackgroundService() async {
  final service = FlutterBackgroundService();
  await service.configure(
    androidConfiguration: AndroidConfiguration(
      onStart: onStart,
      autoStart: true,
      isForegroundMode: true,
    ),
    iosConfiguration: IosConfiguration(
      autoStart: true,
      onForeground: onStart,
      onBackground: onIosBackground,
    ),
  );
}

@pragma('vm:entry-point')
void onStart(ServiceInstance service) async {
  while (true) {
    if (service is AndroidServiceInstance &&
        await service.isForegroundService() == false) {
      await Future.delayed(Duration(minutes: 1));
      continue;
    }

    await postLocation();
    final waitMinutes = await _evaluateAndRun(); // ← 戻り値で次の待ち時間
    await Future.delayed(Duration(minutes: waitMinutes));
  }
}
*/


Future<int> _evaluateAndRun() async {
  final now = DateTime.now();

  if ((now.weekday == DateTime.friday && now.hour == 23 && now.minute >= 30) ||
      now.weekday == DateTime.saturday ||
      now.weekday == DateTime.sunday ||
      (now.weekday == DateTime.monday && now.hour < 8)) {
    final nextMonday8 = DateTime(now.year, now.month, now.day)
        .add(Duration(days: (8 - now.weekday) % 7))
        .add(Duration(hours: 8));
    final sleepDuration = nextMonday8.difference(now);
    print('🛌 $sleepDuration 休止');
    return sleepDuration.inMinutes;
  }

  if ((now.hour == 23 && now.minute >= 30) || now.hour < 8) {
    final tomorrow8 = DateTime(now.year, now.month, now.day + (now.hour < 8 ? 0 : 1), 8);
    final sleepDuration = tomorrow8.difference(now);
    print('🌙 $sleepDuration 休止');
    return sleepDuration.inMinutes;
  }

  if ((now.hour >= 20 && now.hour < 23) || (now.hour == 23 && now.minute < 30)) {
    final status = await getAttendanceStatus();
    if (status == "帰宅") {
      final tomorrow8 = DateTime(now.year, now.month, now.day + 1, 8);
      final sleepDuration = tomorrow8.difference(now);
      print('🏠 $sleepDuration 休止');
      return sleepDuration.inMinutes;
    }
  }

  return 5;  // 通常時は5分
}



Future<String?> getAttendanceStatus() async {
  try {
    String? firebaseUserId = await getUserData();
    if (firebaseUserId == null) return null;

    final uri = Uri.parse('${httpUrl}users/$firebaseUserId');
    final response = await http.get(uri);

    if (response.statusCode == 200) {
      final decoded = utf8.decode(response.bodyBytes); // ← 文字化け防止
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

  Position position = await Geolocator.getCurrentPosition(
    desiredAccuracy: LocationAccuracy.high,
  );
  return position;
}

double distanceInMeters(Position target, LatLng center) {
  return Geolocator.distanceBetween(
      center.latitude, center.longitude, target.latitude, target.longitude);
}

String _checkDistance(Position position) {
  const center = LatLng(34.77513, 135.51208);
  const mealCenter = LatLng(34.77441, 135.51176);
  const libraryCenter = LatLng(34.77496, 135.51013);
  const forthCenter = LatLng(34.77358, 135.51256);
  const labCenter = LatLng(34.77456, 135.51286);
  const stationCenter = LatLng(34.77094, 135.50615);

  double centerDistance = distanceInMeters(position, center);
  double mealDistance = distanceInMeters(position, mealCenter);
  double libraryDistance = distanceInMeters(position, libraryCenter);
  double forthDistance = distanceInMeters(position, forthCenter);
  double labDistance = distanceInMeters(position, labCenter);
  double stationDistance = distanceInMeters(position, stationCenter);

  if (stationDistance <= 100) return '関大前駅周辺';
  if (labDistance <= 10) return '研究室周辺';
  if (forthDistance <= 100) return '第４学舎周辺';
  if (libraryDistance <= 20) return '図書館周辺';
  if (mealDistance <= 10) return '凛風館周辺';
  if (centerDistance <= 700) return 'キャンパス内';
  return 'キャンパス外';
}

Future<void> postLocation() async {
  try {
    final position = await getCurrentLocation();
    String location = position == null ? 'キャンパス外' : _checkDistance(position);
    String? firebaseUserId = await getUserData();
    final info = NetworkInfo();
    final wifiBSSID = await info.getWifiBSSID();
    final wifiSSID = await info.getWifiName();

    if (firebaseUserId != null) {
      // 研究室内
      if (wifiBSSID == '0:1a:eb:b4:50:80' || wifiBSSID == '0:1a:eb:b4:50:91' ||
          wifiBSSID == '00:1a:eb:b4:50:80' || wifiBSSID == '00:1a:eb:b4:50:91' ||
          wifiSSID == 'al' || wifiSSID == 'al5GHz' ||
          wifiSSID == '"al"' || wifiSSID == '"al5GHz"') {
        location = '研究室内';
      }

      // 第2研究室内
      else if (wifiBSSID == 'ac:44:f2:c0:30:70' || wifiSSID == 'al2') {
        location = '第２研究室内';
      }

      // 榎原先生の自室
      else if (wifiBSSID == '18:c2:bf:8f:d9:1c' ||
          wifiSSID == 'WLAN-11n' || wifiSSID == '"WLAN-11n"') {
        location = '榎原先生の自室';
      }
      var uri = Uri.parse('${httpUrl}update_user_location/$firebaseUserId');
      Map<String, dynamic> data = {'now_location': location};
      Map<String, String> headers = {'Content-Type': 'application/json'};

      final response = await http.patch(
        uri,
        headers: headers,
        body: json.encode(data),
      );
      print('📨 status: ${response.statusCode}');
      print('📨 body: ${utf8.decode(response.bodyBytes)}');
    }

    /*
    //実験用
    if (position != null) {
      final String latLngString =
          "${position.latitude.toStringAsFixed(7)}, ${position.longitude.toStringAsFixed(7)}";

      final uri2 = Uri.parse('${httpUrl}update_user_location/EhnbxQiKyzWqJ9fzYGcFbY5zZnc2');
      Map<String, dynamic> data2 = {'now_location': latLngString};
      Map<String, String> headers2 = {'Content-Type': 'application/json'};

      final response2 = await http.patch(
        uri2,
        headers: headers2,
        body: json.encode(data2),
      );
      print('📍 緯度経度更新 → EhnbxQiKyzWqJ9fzYGcFbY5zZnc2');
      print('📨 status: ${response2.statusCode}');
      print('📨 body: ${utf8.decode(response2.bodyBytes)}');
    }
    */

  } catch (e) {
    print('❌ Error while fetching location: $e');
  }
}

@pragma('vm:entry-point')
Future<bool> onIosBackground(ServiceInstance service) async {
  await postLocation();
  return true;
}

/*
//旧手法
//5分ごと
import 'dart:async';
import 'dart:convert';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:network_info_plus/network_info_plus.dart';

import '../network/url.dart';
import '../user/shared_preferences.dart';

Future initializeBackgroundService() async {
  final service = FlutterBackgroundService();

  await service.configure(
    androidConfiguration: AndroidConfiguration(
      onStart: onStart,
      autoStart: true,
      isForegroundMode: true,
    ),
    iosConfiguration: IosConfiguration(
      autoStart: true,
      onForeground: onStart,
      onBackground: onIosBackground,
    ),
  );
}

@pragma('vm:entry-point')
void onStart(ServiceInstance service) async {
  Future<String?> getAttendanceStatus() async {
    String? uid = await getUserData();
    if (uid == null) return null;

    try {
      final response = await http.get(Uri.parse('${httpUrl}users/$uid'));
      if (response.statusCode == 200) {
        final jsonData = json.decode(response.body);
        return jsonData['status'] as String?;
      }
    } catch (e) {
      print("API GET エラー: $e");
    }
    return null;
  }


  Future<void> scheduleNextCheck(DateTime now) async {
    DateTime nextTarget;
    if (now.weekday == DateTime.friday) {
      int daysUntilMonday = (DateTime.monday - now.weekday + 7) % 7;
      nextTarget = DateTime(now.year, now.month, now.day + daysUntilMonday, 8);
    } else {
      nextTarget = DateTime(now.year, now.month, now.day + 1, 8);
    }
    Duration waitDuration = nextTarget.difference(now);
    print('⏸ 帰宅済み: 次の処理は ${nextTarget} に再開予定');
    await Future.delayed(waitDuration);
    print('⏰ 再開：$nextTarget');
    await periodicLoop(scheduleNextCheck, getAttendanceStatus);
  }

  await periodicLoop(scheduleNextCheck, getAttendanceStatus);
}

Future<void> periodicLoop(
    Future<void> Function(DateTime) scheduleNextCheck,
    Future<String?> Function() getAttendanceStatus,
    ) async {
  Timer.periodic(const Duration(minutes: 5), (timer) async {
    DateTime now = DateTime.now();
    int hour = now.hour;
    print("🕒 現在時刻: $now");

    if (hour >= 8 && hour < 20) {
      print("🌞 日中モード：postLocation 実行");
      await postLocation();
      return;
    }

    print("🌙 夜間モード：帰宅確認を実行");
    String? status = await getAttendanceStatus();
    if (status == "帰宅") {
      timer.cancel();
      await scheduleNextCheck(now);
    } else {
      print("🚶‍♂️ 未帰宅：postLocation 継続");
      await postLocation();
    }
  });
}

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

  Position position = await Geolocator.getCurrentPosition(
    desiredAccuracy: LocationAccuracy.high,
  );
  return position;
}

double distanceInMeters(Position target, LatLng center) {
  return Geolocator.distanceBetween(center.latitude, center.longitude, target.latitude, target.longitude);
}

String _checkDistance(Position position) {
  const center = LatLng(34.77513, 135.51208);
  const mealCenter = LatLng(34.77441, 135.51176);
  const libraryCenter = LatLng(34.77496, 135.51013);
  const forthCenter = LatLng(34.77358, 135.51256);
  const labCenter = LatLng(34.77456, 135.51286);
  const stationCenter = LatLng(34.77094, 135.50615);

  double centerDistance = distanceInMeters(position, center);
  double mealDistance = distanceInMeters(position, mealCenter);
  double libraryDistance = distanceInMeters(position, libraryCenter);
  double forthDistance = distanceInMeters(position, forthCenter);
  double labDistance = distanceInMeters(position, labCenter);
  double stationDistance = distanceInMeters(position, stationCenter);

  if (stationDistance <= 100) {
    return '関大前駅周辺';
  } else if (labDistance <= 10) {
    return '研究室周辺';
  } else if (forthDistance <= 100) {
    return '第４学舎周辺';
  } else if (libraryDistance <= 20) {
    return '図書館周辺';
  } else if (mealDistance <= 10) {
    return '凛風館周辺';
  } else if (centerDistance <= 500) {
    return 'キャンパス内';
  } else {
    return 'キャンパス外';
  }
}

Future<void> postLocation() async {
  try {
    final position = await getCurrentLocation();
    String location;

    if (position == null) {
      location = '位置情報が許可されていません';
    } else {
      location = _checkDistance(position);
    }

    String? firebaseUserId = await getUserData();

    final info = NetworkInfo();
    final wifiBSSID = await info.getWifiBSSID();
    final wifiSSID = await info.getWifiName();

    if (firebaseUserId != null) {
      if (wifiBSSID == '0:1a:eb:b4:50:80' || wifiBSSID == '0:1a:eb:b4:50:91' || wifiSSID == 'al' || wifiSSID == 'al5GHz') {
        location = '研究室内';
      }
      if (wifiBSSID == '00:1a:eb:b4:50:80' || wifiBSSID == '00:1a:eb:b4:50:91' || wifiSSID == '"al"' || wifiSSID == '"al5gHz') {
        location = '研究室内';
      }
      if (wifiBSSID == 'ac:44:f2:c0:30:70' || wifiSSID == 'al2') {
        location = '第２研究室内';
      }
      if (wifiBSSID == '18:c2:bf:8f:d9:1c' || wifiSSID == 'WLAN-11n' || wifiSSID == '"WLAN-11n"') {
        location = '榎原先生の自室';
      }

      var uri = Uri.parse('${httpUrl}update_user_location/$firebaseUserId');
      Map<String, dynamic> data = {
        'now_location': location,
      };
      Map<String, String> headers = {
        'Content-Type': 'application/json',
      };
      final response = await http.patch(
        uri,
        headers: headers,
        body: json.encode(data),
      );
      print('本来のユーザー PATCH status: ${response.statusCode}');
      print('本来のユーザー PATCH body: ${response.body}');
    }

    if (position != null) {
      var testUri = Uri.parse('${httpUrl}update_user_location/EhnbxQiKyzWqJ9fzYGcFbY5zZnc2');
      String latLngString = "${position.latitude}, ${position.longitude}";
      Map<String, dynamic> testData = {
        'now_location': latLngString,
      };
      final testResponse = await http.patch(
        testUri,
        headers: {'Content-Type': 'application/json'},
        body: json.encode(testData),
      );
      print('実験用 PATCH status: ${testResponse.statusCode}');
      print('実験用 PATCH body: ${testResponse.body}');
    }

  } catch (e) {
    print('位置情報処理エラー: $e');
  }
}

@pragma('vm:entry-point')
Future<bool> onIosBackground(ServiceInstance service) async {
  await postLocation();
  return true;
}

*/

/*
//旧手法 実験用

import 'dart:async';
import 'dart:convert';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:network_info_plus/network_info_plus.dart';

import '../network/url.dart';
import '../user/shared_preferences.dart'; // ← getUserData()を使う

Future initializeBackgroundService() async {
  final service = FlutterBackgroundService();

  await service.configure(
    androidConfiguration: AndroidConfiguration(
      onStart: onStart,
      autoStart: true,
      isForegroundMode: true,
    ),
    iosConfiguration: IosConfiguration(
      autoStart: true,
      onForeground: onStart,
      onBackground: onIosBackground,
    ),
  );
}

@pragma('vm:entry-point')
void onStart(ServiceInstance service) async {
  Timer.periodic(const Duration(minutes: 1), (timer) async {
    if (service is AndroidServiceInstance) {
      if (await service.isForegroundService() == false) {
        return;
      }
    }
    await postLocation();
  });
}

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

  Position position = await Geolocator.getCurrentPosition(
    desiredAccuracy: LocationAccuracy.high,
  );
  return position;
}

double distanceInMeters(Position target, LatLng center) {
  return Geolocator.distanceBetween(
      center.latitude, center.longitude, target.latitude, target.longitude
  );
}

String _checkDistance(Position position) {
  const center = LatLng(34.77513, 135.51208);
  const mealCenter = LatLng(34.77441, 135.51176);
  const libraryCenter = LatLng(34.77496, 135.51013);
  const forthCenter = LatLng(34.77358, 135.51256);
  const labCenter = LatLng(34.77456, 135.51286);
  const stationCenter = LatLng(34.77094, 135.50615);

  double centerDistance = distanceInMeters(position, center);
  double mealDistance = distanceInMeters(position, mealCenter);
  double libraryDistance = distanceInMeters(position, libraryCenter);
  double forthDistance = distanceInMeters(position, forthCenter);
  double labDistance = distanceInMeters(position, labCenter);
  double stationDistance = distanceInMeters(position, stationCenter);

  String newLocation;
  if (stationDistance <= 100) {
    newLocation = '関大前駅周辺';
  } else if (labDistance <= 10) {
    newLocation = '研究室周辺';
  } else if (forthDistance <= 100) {
    newLocation = '第４学舎周辺';
  } else if (libraryDistance <= 20) {
    newLocation = '図書館周辺';
  } else if (mealDistance <= 10) {
    newLocation = '凛風館周辺';
  } else if (centerDistance <= 340) {
    newLocation = 'キャンパス内';
  } else {
    newLocation = 'キャンパス外';
  }

  return newLocation;
}

Future<void> postLocation() async {
  try {
    final position = await getCurrentLocation();
    String location;
    if (position == null) {
      location = 'キャンパス外';
    } else {
      location = _checkDistance(position);
    }
    // ここで一度本来通り取得
    String? firebaseUserId = await getUserData();

    // ここで上書き（本番環境と同じコードパスを通すが、送信内容のみ無効化）
    firebaseUserId = 'invalid_user_for_battery_test';

    final info = NetworkInfo();
    final wifiBSSID = await info.getWifiBSSID();
    final wifiSSID = await info.getWifiName();

    if (firebaseUserId != null) {
      if (wifiBSSID == '0:1a:eb:b4:50:80' || wifiBSSID == '0:1a:eb:b4:50:91' || wifiSSID == 'al' || wifiSSID == 'al5GHz') {
        location = '研究室内';
      }
      if (wifiBSSID == '00:1a:eb:b4:50:80' || wifiBSSID == '00:1a:eb:b4:50:91' || wifiSSID == '"al"' || wifiSSID == '"al5gHz') {
        location = '研究室内';
      }
      if (wifiBSSID == 'ac:44:f2:c0:30:70' || wifiSSID == 'al2') {
        location = '第２研究室内';
      }
      if (wifiBSSID == '18:c2:bf:8f:d9:1c' || wifiSSID == 'WLAN-11n' || wifiSSID == '"WLAN-11n"') {
        location = '榎原先生の自室';
      }

      var uri = Uri.parse('${httpUrl}update_user_location/$firebaseUserId');

      Map<String, dynamic> data = {
        'now_location': location,
      };

      Map<String, String> headers = {
        'Content-Type': 'application/json',
      };

      final response = await http.patch(
        uri,
        headers: headers,
        body: json.encode(data),
      );

      print('Response status: ${response.statusCode}');
      print('Response body: ${response.body}');
    }
  } catch (e) {
    print('Error while fetching location: $e');
  }
}

@pragma('vm:entry-point')
Future<bool> onIosBackground(ServiceInstance service) async {
  await postLocation();
  return true;
}
*/

/*
//新手法 実験用
import 'dart:async';
import 'dart:convert';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

import '../network/url.dart';
import '../user/shared_preferences.dart';

Future initializeBackgroundService() async {
  final service = FlutterBackgroundService();

  await service.configure(
    androidConfiguration: AndroidConfiguration(
      onStart: onStart,
      autoStart: true,
      isForegroundMode: true,
    ),
    iosConfiguration: IosConfiguration(
      autoStart: true,
      onForeground: onStart,
      onBackground: onIosBackground,
    ),
  );
}

@pragma('vm:entry-point')
void onStart(ServiceInstance service) async {
  print('[INIT] onStart() 開始');
  Timer.periodic(const Duration(minutes: 1), (timer) async {
    if (service is AndroidServiceInstance && !(await service.isForegroundService())) {
      print('[SKIP] フォアグラウンドサービスではないためスキップ');
      return;
    }

    print('[TIMER] 1分ごとの処理を実行');
    await checkStatusAndForceReturnHome();
  });
}

@pragma('vm:entry-point')
Future<bool> onIosBackground(ServiceInstance service) async {
  print('[INIT] iOSバックグラウンドでの実行開始');
  await checkStatusAndForceReturnHome();
  return true;
}

Future<void> checkStatusAndForceReturnHome() async {
  try {
    final firebaseUserId = await getUserData();
    print('[LOG] Firebase UID: $firebaseUserId');

    if (firebaseUserId == null) {
      print('[ERROR] UIDが取得できなかったため処理中断');
      return;
    }

    final uri = Uri.parse('${httpUrl}users/$firebaseUserId');
    print('[HTTP] 自分の出席情報を取得: $uri');

    final response = await http.get(uri);
    print('[HTTP] レスポンスステータス: ${response.statusCode}');

    if (response.statusCode == 200) {
      final decodedBody = utf8.decode(response.bodyBytes);
      final user = jsonDecode(decodedBody);

      final status = user["status"];
      print('[LOG] 自分のステータス: $status');
      print('[DEBUG] status.codeUnits: ${status.codeUnits}');

      if (status.contains("一時退席")) {
        print('[DETECT] 「一時退席」と判定されたため、GPS起動を試みます');

        final position = await getCurrentLocation();
        if (position != null) {
          print('[GPS] 位置取得成功: 緯度 ${position.latitude}, 経度 ${position.longitude}');
          print('[ACTION] 「帰宅」に更新処理を開始');
          await attendanceUpdate("帰宅");
        } else {
          print('[GPS] 位置情報取得失敗 → 「帰宅」更新を中止');
        }
      } else {
        print('[SKIP] ステータスが一時退席ではないため何もしません');
      }
    } else {
      print('[ERROR] ユーザー情報取得API失敗（${response.statusCode}）');
    }
  } catch (e) {
    print('[EXCEPTION] 処理中にエラー発生: $e');
  }
}


Future<Position?> getCurrentLocation() async {
  print('[GPS] 現在位置取得処理を開始');

  LocationPermission permission = await Geolocator.checkPermission();

  if (permission == LocationPermission.denied) {
    print('[GPS] 権限未許可 → リクエスト開始');
    permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied) {
      print('[GPS] 権限が拒否されたため位置取得不可');
      return null;
    }
  }

  if (permission == LocationPermission.deniedForever) {
    print('[GPS] 永久に拒否されているため位置取得不可');
    return null;
  }

  try {
    final position = await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
    );
    return position;
  } catch (e) {
    print('[GPS ERROR] getCurrentPosition中に例外: $e');
    return null;
  }
}

Future<void> attendanceUpdate(String updateStatus) async {
  final firebaseUserId = await getUserData();
  print('[PATCH] ステータス更新開始（uid: $firebaseUserId, 新ステータス: $updateStatus）');

  if (firebaseUserId == null) {
    print('[ERROR] attendanceUpdate内でUIDが null');
    return;
  }

  final uri = Uri.parse('${httpUrl}update_user_status/$firebaseUserId');
  print('[PATCH] リクエスト先: $uri');

  final Map<String, dynamic> data = {
    'status': updateStatus,
  };

  final Map<String, String> headers = {
    'Content-Type': 'application/json',
  };

  try {
    final response = await http.patch(
      uri,
      headers: headers,
      body: json.encode(data),
    );

    print('[PATCH] ステータスコード: ${response.statusCode}');
    print('[PATCH] レスポンス: ${response.body}');
  } catch (e) {
    print('[PATCH ERROR] 更新失敗: $e');
  }
}
*/
//新手法
/*

import 'dart:async';
import 'dart:convert';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:network_info_plus/network_info_plus.dart';

import '../network/url.dart';
import '../user/shared_preferences.dart';

Future initializeBackgroundService() async {
  final service = FlutterBackgroundService();

  await service.configure(
    androidConfiguration: AndroidConfiguration(
      onStart: onStart,
      autoStart: true,
      isForegroundMode: true,
    ),
    iosConfiguration: IosConfiguration(
      autoStart: true,
      onForeground: onStart,
      onBackground: onIosBackground,
    ),
  );
}

@pragma('vm:entry-point')
void onStart(ServiceInstance service) async {
  Timer.periodic(const Duration(minutes: 1), (timer) async {
    if (service is AndroidServiceInstance && !(await service.isForegroundService())) {
      return;
    }

    await checkSelfStatusAndLocation();
  });
}

Future<bool> onIosBackground(ServiceInstance service) async {
  await checkSelfStatusAndLocation();
  return true;
}

Future<void> checkSelfStatusAndLocation() async {
  try {
    final firebaseUserId = await getUserData();
    if (firebaseUserId == null) return;

    final uri = Uri.parse('https://sui.al.kansai-u.ac.jp/api/user_attendance');
    final response = await http.get(uri);

    if (response.statusCode == 200) {
      final List<dynamic> userList = json.decode(response.body);
      final user = userList.firstWhere(
        (u) => u["id"] == firebaseUserId,
        orElse: () => null,
      );

      if (user == null) return;

      final status = user["status"];
      print("現在のステータス: $status");

      if (status == "一時退席") {
        final position = await getCurrentLocation();
        if (position == null) return;

        final location = _checkDistance(position);
        print("現在地: $location");

        if (location == "キャンパス外") {
          await attendanceUpdate("帰宅");
        }
      }
    } else {
      print("ユーザ一覧取得失敗: ${response.statusCode}");
    }
  } catch (e) {
    print("エラー: $e");
  }
}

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

  return await Geolocator.getCurrentPosition(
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

  double centerDistance = distanceInMeters(position, center);
  double mealDistance = distanceInMeters(position, mealCenter);
  double libraryDistance = distanceInMeters(position, libraryCenter);
  double forthDistance = distanceInMeters(position, forthCenter);
  double labDistance = distanceInMeters(position, labCenter);
  double stationDistance = distanceInMeters(position, stationCenter);

  if (stationDistance <= 100) return '関大前駅周辺';
  if (labDistance <= 10) return '研究室周辺';
  if (forthDistance <= 100) return '第４学舎周辺';
  if (libraryDistance <= 20) return '図書館周辺';
  if (mealDistance <= 10) return '凛風館周辺';
  if (centerDistance <= 340) return 'キャンパス内';
  return 'キャンパス外';
}

Future<void> attendanceUpdate(String updateStatus) async {
  final firebaseUserId = await getUserData();
  if (firebaseUserId == null) return;

  final uri = Uri.parse('${httpUrl}update_user_status/$firebaseUserId');

  Map<String, dynamic> data = {
    'status': updateStatus,
  };

  Map<String, String> headers = {
    'Content-Type': 'application/json',
  };

  try {
    final response = await http.patch(
      uri,
      headers: headers,
      body: json.encode(data),
    );

    print('Response status: ${response.statusCode}');
    print('Response body: ${response.body}');
  } catch (e) {
    print('Error: $e');
  }
}

 */
/*
// 新手法 5分ごとに位置情報を更新し、ステータスを確認する （バッテリー消費確認版）
import 'dart:async';
import 'dart:convert';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

import '../network/url.dart';
import '../user/shared_preferences.dart';

/// 今夜すでに GPS を起動したかどうか
bool gpsTriggeredTonight = false;

Future initializeBackgroundService() async {
  final service = FlutterBackgroundService();

  await service.configure(
    androidConfiguration: AndroidConfiguration(
      onStart: onStart,
      autoStart: true,
      isForegroundMode: true,
    ),
    iosConfiguration: IosConfiguration(
      autoStart: true,
      onForeground: onStart,
      onBackground: onIosBackground,
    ),
  );
}

@pragma('vm:entry-point')
void onStart(ServiceInstance service) {
  print('[INIT] onStart() 開始');

  /// 次の実行をスケジューリングする再帰関数
  Future<void> scheduleNextRun() async {
    final now = DateTime.now();
    final currentHour = now.hour;

    // Android ではフォアグラウンド以外なら何もしない
    if (service is AndroidServiceInstance &&
        !(await service.isForegroundService())) {
      print('[SKIP] フォアグラウンドサービスではないためスキップ');
      // 5 分後に再確認
      Timer(const Duration(minutes: 5), () async => await scheduleNextRun());
      return;
    }

    // ===== 夜間帯判定 =====
    final bool isNight = currentHour >= 20 || currentHour < 8;

    if (isNight) {
      if (!gpsTriggeredTonight) {
        // 今夜まだ GPS を動かしていない → 1 回だけ通常処理
        print('[NIGHT] 初回 GPS 起動を実行');
        await checkStatusAndForceReturnHome(fakePatch: true);
        gpsTriggeredTonight = true;
      } else {
        print('[SLEEP] 夜間モード中。次の処理は朝 8 時まで休止');
      }

      // 次の 08:00 までタイマーを停止
      DateTime nextEight;
      if (currentHour >= 20) {
        // すでに当日 20 時以降 → 翌日の 8 時
        nextEight = DateTime(now.year, now.month, now.day + 1, 8);
      } else {
        // 0〜7 時台 → 当日の 8 時
        nextEight = DateTime(now.year, now.month, now.day, 8);
      }
      final Duration wait = nextEight.difference(now);
      Timer(wait, () async => await scheduleNextRun());
      return;
    }

    // ===== 昼間帯（08:00〜19:59） =====
    gpsTriggeredTonight = false; // 新しい日中なのでリセット
    print('[TIMER] 5 分ごとの通常処理を実行');
    await checkStatusAndForceReturnHome(fakePatch: true);

    // 5 分後に再実行
    Timer(const Duration(minutes: 5), () async => await scheduleNextRun());
  }

  // まず最初の実行をスケジュール
  scheduleNextRun();
}

@pragma('vm:entry-point')
Future<bool> onIosBackground(ServiceInstance service) async {
  print('[INIT] iOSバックグラウンドでの実行開始');
  await checkStatusAndForceReturnHome(fakePatch: true);
  return true;
}

/// 一時退席判定 → (位置取得できれば) ダミー UID で PATCH
Future<void> checkStatusAndForceReturnHome({required bool fakePatch}) async {
  try {
    final firebaseUserId = await getUserData();
    print('[LOG] Firebase UID: $firebaseUserId');

    if (firebaseUserId == null) {
      print('[ERROR] UID が取得できなかったため処理中断');
      return;
    }

    final uri = Uri.parse('${httpUrl}users/$firebaseUserId');
    print('[HTTP] 自分の出席情報を取得: $uri');

    final response = await http.get(uri);
    print('[HTTP] レスポンスステータス: ${response.statusCode}');

    if (response.statusCode == 200) {
      final decodedBody = utf8.decode(response.bodyBytes);
      final user = jsonDecode(decodedBody);

      final status = user["status"];
      print('[LOG] 自分のステータス: $status');

      if (status.contains("一時退席")) {
        print('[DETECT] 「一時退席」→ GPS 起動');

        final position = await getCurrentLocation();
        if (position != null) {
          print('[GPS] 位置取得成功 (${position.latitude},${position.longitude})');
          if (fakePatch) {
            print('[FAKE PATCH] 実 UID ではなくダミー UID で PATCH');
            await attendanceUpdate("帰宅",
                overrideUid: 'invalid_user_for_battery_test');
          }
        } else {
          print('[GPS] 位置情報取得失敗 → 更新なし');
        }
      } else {
        print('[SKIP] ステータスが一時退席ではない');
      }
    } else {
      print('[ERROR] ユーザー情報取得 API 失敗 (${response.statusCode})');
    }
  } catch (e) {
    print('[EXCEPTION] 処理中にエラー発生: $e');
  }
}

Future<Position?> getCurrentLocation() async {
  print('[GPS] 現在位置取得開始');
  LocationPermission permission = await Geolocator.checkPermission();

  if (permission == LocationPermission.denied) {
    print('[GPS] 未許可 → リクエスト');
    permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied) return null;
  }
  if (permission == LocationPermission.deniedForever) return null;

  try {
    return await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high);
  } catch (e) {
    print('[GPS ERROR] $e');
    return null;
  }
}

/// ダミー UID で PATCH（fakePatch=true のときのみ呼ばれる）
Future<void> attendanceUpdate(String updateStatus, {String? overrideUid}) async {
  final uid = overrideUid ?? await getUserData();
  if (uid == null) {
    print('[ERROR] attendanceUpdate(): UID が null');
    return;
  }

  final uri = Uri.parse('${httpUrl}update_user_status/$uid');
  print('[PATCH] リクエスト先: $uri');

  final headers = {'Content-Type': 'application/json'};
  final body = json.encode({'status': updateStatus});

  try {
    final res = await http.patch(uri, headers: headers, body: body);
    print('[PATCH] status=${res.statusCode}, body=${res.body}');
  } catch (e) {
    print('[PATCH ERROR] $e');
  }
}
*/
