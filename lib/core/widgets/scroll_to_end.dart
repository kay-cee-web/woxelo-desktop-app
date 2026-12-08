import 'package:flutter/widgets.dart';

/// Shows the end of a chat once it is laid out. A list only guesses its length
/// until its last rows are built, so one jump can stop short: keep going until
/// the end stays put.
void scrollToEnd(ScrollController controller, [int tries = 12]) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!controller.hasClients) return;
    final position = controller.position;
    if (position.pixels >= position.maxScrollExtent) return;
    controller.jumpTo(position.maxScrollExtent);
    if (tries > 1) scrollToEnd(controller, tries - 1);
  });
}
