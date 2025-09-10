import 'dart:convert';
import 'package:flutter/material.dart';
import '../../domain/chat_data.dart';
import 'package:http/http.dart' as http;

import '../../header_footer_drawer/footer.dart';
import '../../network/url.dart';

class ChatMemberAddPage extends StatefulWidget {
  final GroupChatRoomData groupChatRoomData;
  final List<GroupChatMember> groupChatNotUsers;

  const ChatMemberAddPage(
      {Key? key,
        required this.groupChatRoomData,
        required this.groupChatNotUsers})
      : super(key: key);

  @override
  State<ChatMemberAddPage> createState() => _ChatMemberAddPage();
}

class _ChatMemberAddPage extends State<ChatMemberAddPage> {
  List<String> newMember = [];

  void itemChange(bool val, int index, List<GroupChatMember> memberList) {
    memberList[index].join = val;
  }

  Future addMember(List<GroupChatMember> newGroupChatMembers,
      GroupChatRoomData groupChatRoomData) async {
    for (int i = 0; i < newGroupChatMembers.length; i++) {
      if (newGroupChatMembers[i].join == true) {
        newMember.add(newGroupChatMembers[i].id);
      }
    }

    if (newMember.isEmpty) {
      throw '追加するメンバーがいません。';
    }

    final url = Uri.parse('${httpUrl}add_members/${groupChatRoomData.id}');
    final response = await http.post(
      url,
      headers: {
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'member_ids': newMember,
      }),
    );

    if (response.statusCode == 200) {
      final responseData = jsonDecode(response.body);
      print('Response data: $responseData');
    } else {
      print('Request failed with status: ${response.statusCode}');
    }
  }

  @override
  Widget build(BuildContext context) {
    // ✨ 非表示にしたいIDを除外
    final filteredMembers = widget.groupChatNotUsers
        .where((user) => ![
      'tERUcUIEJAcS8kHqvsxsighdDs93', // 旧ahi
      'EhnbxQiKyzWqJ9fzYGcFbY5zZnc2', // 旧徳永
      'Ag7hbyi5FbhcyGjSk8OwTBSepRU2', // poom
    ].contains(user.id))
        .toList();

    return Theme(
      data: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSwatch(primarySwatch: Colors.red),
      ),
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.red[100],
          centerTitle: true,
          title: const Text('メンバー追加'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios),
            onPressed: () {
              Navigator.pop(context);
            },
          ),
          actions: [
            Center(
              child: ElevatedButton(
                onPressed: () async {
                  try {
                    await addMember(widget.groupChatNotUsers, widget.groupChatRoomData);
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (context) => const Footer(pageNumber: 2),
                      ),
                    );

                    const snackBar = SnackBar(
                      backgroundColor: Colors.green,
                      content: Text('新しいメンバーを追加しました'),
                    );
                    ScaffoldMessenger.of(context).showSnackBar(snackBar);
                  } catch (e) {
                    final snackBar = SnackBar(
                      backgroundColor: Colors.red,
                      content: Text(e.toString()),
                    );
                    ScaffoldMessenger.of(context).showSnackBar(snackBar);
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                ),
                child: const Text("追加"),
              ),
            ),
          ],
        ),
        body: Scrollbar(
          child: ListView.builder(
            itemCount: filteredMembers.length,
            shrinkWrap: true,
            itemBuilder: (context, index) {
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 10),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Colors.grey,
                    radius: 20,
                    backgroundImage: filteredMembers[index].imageURL != ''
                        ? Image.network(
                      filteredMembers[index].imageURL,
                      fit: BoxFit.cover,
                      errorBuilder: (c, o, s) {
                        return const Icon(Icons.error, color: Colors.red);
                      },
                    ).image
                        : const AssetImage('assets/images/default.png'),
                  ),
                  title: Text(filteredMembers[index].name),
                  subtitle: Text(filteredMembers[index].group),
                  trailing: Checkbox(
                    value: filteredMembers[index].join,
                    onChanged: (bool? val) {
                      setState(() {
                        // 元リストから該当ユーザーを探して更新
                        final id = filteredMembers[index].id;
                        final originalIndex = widget.groupChatNotUsers.indexWhere((e) => e.id == id);
                        if (originalIndex != -1) {
                          itemChange(val!, originalIndex, widget.groupChatNotUsers);
                        }
                      });
                    },
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
