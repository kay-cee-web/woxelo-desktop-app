import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The web's sessionStorage `pendingReactContinuePrompt` ({ slug, text }): a
/// message typed on Home's "continue" card for a project that already exists.
/// The React builders and the App Converter send it once, when they open.
class ContinuePrompt extends Notifier<({String slug, String text})?> {
  @override
  ({String slug, String text})? build() => null;

  void stage(String slug, String text) => state = (slug: slug, text: text);

  /// Reads and clears, so it can't be sent (and paid for) twice. Null when
  /// what is staged belongs to another project.
  String? take(String slug) {
    final staged = state;
    if (staged == null || staged.slug != slug) return null;
    state = null;
    return staged.text;
  }
}

final continuePromptProvider = NotifierProvider<ContinuePrompt, ({String slug, String text})?>(ContinuePrompt.new);
