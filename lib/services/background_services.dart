//workmanager
import 'dart:async';
import 'dart:convert';
//import 'package:flutter_background_service/flutter_background_service.dart';

import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:network_info_plus/network_info_plus.dart';
import '../network/url.dart';
import '../user/shared_preferences.dart';
import 'dart:io'; //デバイス判定用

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
  }
}
*/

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

  if (stationDistance <= 150) return '関大前駅周辺';

  if (labDistance <= 15) {
    if (Platform.isIOS) {
      return '研究室内'; // iOS の場合
    } else {
      return '研究室周辺'; // Android など他OS
    }
  }

  if (forthDistance <= 100) return '第４学舎周辺';
  if (libraryDistance <= 20) return '図書館周辺';
  if (mealDistance <= 10) return '凛風館周辺';
  if (centerDistance <= 600) return 'キャンパス内';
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
      if (wifiBSSID == '0:1a:eb:b4:50:80' ||
          wifiBSSID == '0:1a:eb:b4:50:91' ||
          wifiBSSID == '00:1a:eb:b4:50:80' ||
          wifiBSSID == '00:1a:eb:b4:50:91' ||
          wifiSSID == 'al' ||
          wifiSSID == 'al5GHz' ||
          wifiSSID == '"al"' ||
          wifiSSID == '"al5GHz"') {
        location = '研究室内';
      }

      // 第2研究室内
      else if (wifiBSSID == 'ac:44:f2:c0:30:70' || wifiSSID == 'al2') {
        location = '第２研究室内';
      }

      // 榎原先生の自室
      else if (wifiBSSID == '18:c2:bf:8f:d9:1c' ||
          wifiSSID == 'WLAN-11n' ||
          wifiSSID == '"WLAN-11n"') {
        location = '榎原先生の自室';
      }

      var uri = Uri.parse('${httpUrl}update_user_location/$firebaseUserId');
      //android実験用にpoomに送信
      //var uri = Uri.parse('${httpUrl}update_user_location/Ag7hbyi5FbhcyGjSk8OwTBSepRU2');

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

/*
@pragma('vm:entry-point')
Future<bool> onIosBackground(ServiceInstance service) async {
  await postLocation();
  return true;
}
*/