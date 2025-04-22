import 'package:flutter/material.dart';

import 'package:provider/provider.dart';

import '../domain/memo_data.dart';
import '../door_status/door_status_appbar.dart';
import '../gemini/gemini_chat_page.dart';
import '../geo_location/location_member_index.dart';
import '../header_footer_drawer/drawer.dart';
import 'minutes_add_page.dart';
import 'minutes_index_model.dart';
import 'minutes_show_page.dart';

class MemoListPage extends StatelessWidget {
  const MemoListPage({super.key});

  @override
  Widget build(BuildContext context) {
    List<GroupColor> groupColorList = [
      GroupColor('Web班', Colors.cyanAccent.withValues(alpha: 0.7)),
      GroupColor('Net班', Colors.yellow.withValues(alpha: 0.7)),
      GroupColor('機械学習班', Colors.lightGreenAccent.withValues(alpha: 0.7)),
      GroupColor('時間拡大班', Colors.teal.withValues(alpha: 0.7)),
      GroupColor('All', Colors.purpleAccent.withValues(alpha: 0.7)),
    ];

    return ChangeNotifierProvider<MemoListModel>(
      create: (_) => MemoListModel()..fetchMemoList(),
      child: Theme(
        data: ThemeData(
          useMaterial3: true, // Material 3 を有効化
          colorScheme: ColorScheme.fromSwatch(primarySwatch: Colors.blue),
        ),
        child: Scaffold(
          appBar: AppBar(
            actions: [
              Padding(
                padding: const EdgeInsets.all(4.0),
                child: IconButton(
                  icon: const Icon(Icons.location_on),
                  onPressed: () async {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (context) => const GeoLocationIndexPage()),
                    );
                  },
                ),
              ),
              /*
              Padding(
                padding: const EdgeInsets.all(4.0),
                child: IconButton(
                  icon: const Icon(Icons.psychology_alt),
                  onPressed: () async {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (context) => const GeminiChatPage()),
                    );
                  },
                ),
              ),
              */
            ],
            backgroundColor: Colors.blue[100],
            title: const DoorStatusAppbar(),
          ),
          drawer: const UserDrawer(),
          body: Consumer<MemoListModel>(builder: (context, model, child) {
            // ListView(children: widgets)
            return ListView.builder(
              itemCount: groupColorList.length,
              itemBuilder: (BuildContext context, int index) =>
                  _buildList(groupColorList[index], context, model),
            );
          }),
          floatingActionButton:
              Consumer<MemoListModel>(builder: (context, model, child) {
            return FloatingActionButton(
              backgroundColor: Colors.blue[400],
              onPressed: () async {
                final bool? added = await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => AddMemoPage(myData: model.myData!),
                    fullscreenDialog: true,
                  ),
                );

                if (added != null && added) {
                  const snackBar = SnackBar(
                    backgroundColor: Colors.green,
                    content: Text('議事録を追加しました'),
                  );
                  ScaffoldMessenger.of(context).showSnackBar(snackBar);
                }
                model.fetchMemoList();
              },
              tooltip: 'Increment',
              child: const Icon(Icons.add),
            );
          }),
        ),
      ),
    );
  }

  Widget _buildList(
      GroupColor list, BuildContext context, MemoListModel model) {
    return Padding(
      padding: const EdgeInsets.all(2.0),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: ExpansionTile(
          collapsedBackgroundColor: list.color,
          backgroundColor: list.color,
          textColor: Colors.black,
          title: Text(
            list.group,
            style: const TextStyle(fontSize: 18),
          ),
          children: [
            ListTile(
              title: TextButton(
                onPressed: () async {
                  //memolist取得(ミーティング)
                  await model.memoGetList(list.group, 'ミーティング');
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) =>
                          MemoListShow(memoList: model.memoList),
                      fullscreenDialog: true,
                    ),
                  );
                },
                style: TextButton.styleFrom(
                  alignment: Alignment.centerLeft,
                ),
                child: const Text(
                  'ミーティング',
                  style: TextStyle(color: Colors.black),
                  textAlign: TextAlign.left,
                ),
              ),
            ),
            ListTile(
              title: TextButton(
                onPressed: () async {
                  //memolist取得(その他)
                  await model.memoGetList(list.group, 'その他');
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) =>
                          MemoListShow(memoList: model.memoList),
                      fullscreenDialog: true,
                    ),
                  );
                },
                style: TextButton.styleFrom(
                  alignment: Alignment.centerLeft,
                ),
                child: const Text(
                  'その他',
                  style: TextStyle(color: Colors.black),
                  textAlign: TextAlign.left,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
