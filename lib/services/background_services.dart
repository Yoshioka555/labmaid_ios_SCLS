//旧手法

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

  // バックグラウンドサービスの設定
  await service.configure(
    androidConfiguration: AndroidConfiguration(
      onStart: onStart,  // Androidでのバックグラウンド処理
      autoStart: true,
      isForegroundMode: true,
    ),
    iosConfiguration: IosConfiguration(
      autoStart: true,
      onForeground: onStart,  // iOSでフォアグラウンド時の処理
      onBackground: onIosBackground,  // iOSでバックグラウンド時の処理
    ),
  );
}

// バックグラウンドで実行する関数
@pragma('vm:entry-point')
void onStart(ServiceInstance service) async {
  Timer.periodic(const Duration(minutes: 5), (timer) async {
    if (service is AndroidServiceInstance) {
      if (await service.isForegroundService() == false) {
        return;
      }
    }
    // 位置情報を取得してPOSTする処理
    await postLocation();
  });
}


Future<Position?> getCurrentLocation() async {
  LocationPermission permission = await Geolocator.checkPermission();

  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied) {
      // 位置情報の権限が拒否された場合
      print('位置情報の権限が拒否されました。');
      return null;
    }
  }

  if (permission == LocationPermission.deniedForever) {
    // 永久に拒否されている場合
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

// 位置情報をサーバに送信する関数
Future<void> postLocation() async {
  try {
    final position = await getCurrentLocation();
    String location;
    if (position == null) {
      // 位置情報が許可されていない場合は「キャンパス外」に設定
      location = '位置情報が許可されていません';
    } else {
      // 位置情報が許可されている場合は通常の処理
      location = _checkDistance(position);
    }
    String? firebaseUserId = await getUserData();

    // wi-fiの取得
    final info = NetworkInfo();
    final wifiBSSID = await info.getWifiBSSID();
    final wifiSSID = await info.getWifiName();

    //print(wifiBSSID);
    //print(wifiSSID);
    //print(firebaseUserId);

    if (firebaseUserId != null) {

      // ios版のal:0:1a:eb:b4:50:90, al5GHz:0:1a:eb:b4:50:91
      if (wifiBSSID == '0:1a:eb:b4:50:80' || wifiBSSID == '0:1a:eb:b4:50:91' || wifiSSID == 'al' || wifiSSID == 'al5GHz') {
        location = '研究室内';
      }
      // android版のal:00:1a:eb:b4:50:90, al5GHz:00:1a:eb:b4:50:91
      // al: 00:1a:eb:b4:50:80
      if (wifiBSSID == '00:1a:eb:b4:50:80' || wifiBSSID == '00:1a:eb:b4:50:91' || wifiSSID == '"al"' || wifiSSID == '"al5gHz') {
        location = '研究室内';
      }
      if (wifiBSSID == 'ac:44:f2:c0:30:70' || wifiSSID == 'al2') {
        location = '第２研究室内';
      }
      if (wifiBSSID == '18:c2:bf:8f:d9:1c' || wifiSSID == 'WLAN-11n' || wifiSSID == '"WLAN-11n"') {
        location = '榎原先生の自室';
      }

      // サーバに位置情報をPOST
      var uri = Uri.parse('${httpUrl}update_user_location/$firebaseUserId');

      // 送信するデータを作成
      Map<String, dynamic> data = {
        'now_location': location,
        // 他のキーと値を追加
      };

      // リクエストヘッダーを設定
      Map<String, String> headers = {
        'Content-Type': 'application/json', // JSON形式のデータを送信する場合
        // 他のヘッダーを必要に応じて追加
      };

      // HTTP POSTリクエストを送信
      final response = await http.patch(
        uri,
        headers: headers,
        body: json.encode(data), // データをJSON形式にエンコード
      );

      // レスポンスをログに出力（デバッグ用）
      print('Response status: ${response.statusCode}');
      print('Response body: ${response.body}');

    }

  } catch (e) {
    print('Error while fetching location: $e');
  }
}

// iOSのバックグラウンド処理
@pragma('vm:entry-point')
Future<bool> onIosBackground(ServiceInstance service) async {
  await postLocation();
  return true;
}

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