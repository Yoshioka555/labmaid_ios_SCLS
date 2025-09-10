import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:web_socket_channel/web_socket_channel.dart';

import '../domain/user_data.dart';
import '../network/url.dart';

class GeoLocationIndexPage extends StatefulWidget {
  const GeoLocationIndexPage({Key? key}) : super(key: key);

  @override
  GeoLocationIndexPageState createState() => GeoLocationIndexPageState();
}

class GeoLocationIndexPageState extends State<GeoLocationIndexPage> {
  late WebSocketChannel _channel;
  List<UserData> userData = [];

  @override
  void initState() {
    fetchLocationMemberList();
    _connectWebSocket();
    super.initState();
  }

  Future<void> fetchLocationMemberList() async {
    var url = Uri.parse('${httpUrl}users');

    var responseGet = await http.get(url);

    if (responseGet.statusCode == 200) {
      var responseBody = utf8.decode(responseGet.bodyBytes);
      final List<dynamic> body = jsonDecode(responseBody);

      if (mounted) {
        setState(() {
          userData = body
              .map((dynamic json) => UserData.fromJson(json))
              .where((user) => ![
                    'tERUcUIEJAcS8kHqvsxsighdDs93', //旧ahi
                    'EhnbxQiKyzWqJ9fzYGcFbY5zZnc2', //旧徳永
                    'Ag7hbyi5FbhcyGjSk8OwTBSepRU2', //poom
                  ].contains(user.id))
              .toList();
        });
      }
    } else {
      print('リクエストが失敗しました: ${responseGet.statusCode}');
    }
  }

  void _connectWebSocket() {
    _channel = WebSocketChannel.connect(
      Uri.parse('${wsUrl}ws_user_location'),
    );
    _channel.stream.listen((message) {
      final Map<String, dynamic> data = jsonDecode(message);
      final int id = data['user_id'];
      final String location = data['now_location'];
      final String status = data['status'];
      for (int i = 0; i < userData.length; i++) {
        if (userData[i].id == id) {
          setState(() {
            userData[i].location = location;
            userData[i].status = status;
          });
        }
      }
    });
  }

  @override
  void dispose() {
    _channel.sink.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Member Location'),
        leading: IconButton(
          onPressed: () {
            Navigator.pop(context);
          },
          icon: const Icon(Icons.arrow_back_ios),
        ),
        centerTitle: false,
      ),
      body: userData.isNotEmpty
          ? Scrollbar(
              child: ListView.builder(
                itemCount: userData.length,
                shrinkWrap: true,
                itemBuilder: (context, index) {
                  return Container(
                    decoration: const BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: Colors.black12),
                      ),
                    ),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 5, vertical: 10),
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: Colors.grey,
                        radius: 50,
                        backgroundImage: userData[index].imageURL != ''
                            ? Image.network(
                                userData[index].imageURL,
                                fit: BoxFit.cover,
                                errorBuilder: (c, o, s) {
                                  return const Icon(
                                    Icons.error,
                                    color: Colors.red,
                                  );
                                },
                              ).image
                            : const AssetImage('assets/images/default.png'),
                      ),
                      title: Text(userData[index].name),
                      subtitle: Text(
                          '${userData[index].group}　${userData[index].grade}　${userData[index].status}'),
                      trailing: Text(userData[index].location),
                    ),
                  );
                },
              ),
            )
          : Center(
              child: CircularProgressIndicator(
                color: Theme.of(context).primaryColor,
              ),
            ),
    );
  }
}
