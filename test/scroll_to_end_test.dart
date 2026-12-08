import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:woxelo_desktop/core/widgets/scroll_to_end.dart';

void main() {
  testWidgets('reaches the last message when the rows have very different heights', (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    scrollToEnd(controller);
    await tester.pumpWidget(MaterialApp(
      home: ListView(controller: controller, children: [
        for (var i = 0; i < 60; i++) SizedBox(height: i < 30 ? 40 : 700, child: Text('message $i')),
      ]),
    ));
    await tester.pumpAndSettle();
    expect(find.text('message 59'), findsOneWidget);
    expect(controller.offset, controller.position.maxScrollExtent);
  });
}
