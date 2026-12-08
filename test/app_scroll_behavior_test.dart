import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:woxelo_desktop/core/widgets/app_scroll_behavior.dart';

void main() {
  testWidgets('a mouse can drag a tab row sideways by its scrollbar', (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(platform: TargetPlatform.windows),
      scrollBehavior: const AppScrollBehavior(),
      home: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 400,
          height: 50,
          child: SingleChildScrollView(
            controller: controller,
            scrollDirection: Axis.horizontal,
            child: const SizedBox(width: 800, height: 50),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(100, 45), const Offset(250, 0), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(controller.offset, controller.position.maxScrollExtent);
  });
}
