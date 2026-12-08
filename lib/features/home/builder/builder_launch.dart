import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';

/// useBuilderLaunch.js + ReactBuilderNewChat.jsx + AppConverterStart.jsx.
///
/// On the web, Send stashes the prompt in sessionStorage and moves to
/// `/<builder>/new`, which then calls create. A desktop app cannot write into a
/// browser's sessionStorage, so it makes the create call itself, with the same
/// body, and hands the person to the builder once a project exists.
sealed class LaunchResult {
  const LaunchResult();
}

/// A project exists; open its builder at [webPath].
class LaunchCreated extends LaunchResult {
  const LaunchCreated(this.webPath);
  final String webPath;
}

/// The AI answered without building anything yet (`{ type: 'answer', reply }`).
class LaunchReply extends LaunchResult {
  const LaunchReply(this.reply);
  final String reply;
}

class LaunchFailed extends LaunchResult {
  const LaunchFailed(this.message);
  final String message;
}

/// One turn of the pre-project chat.
class ChatTurn {
  const ChatTurn({required this.fromUser, required this.text});
  final bool fromUser;
  final String text;
}

class _ReactBuilder {
  const _ReactBuilder(this.root, this.recordKey, this.builderPath);
  final String root;
  final String recordKey;
  final String builderPath;
}

const _reactBuilders = {
  'react': _ReactBuilder('/react-sites', 'site', '/react-site-builder'),
  'reactMobile': _ReactBuilder('/react-apps', 'site', '/react-app-builder'),
  'funnel': _ReactBuilder('/react-funnels', 'funnel', '/react-funnel-builder'),
};

/// reactSiteNameFrom(): the first six words, at most 50 characters.
String reactSiteNameFrom(String prompt) {
  final words = prompt.trim().split(RegExp(r'\s+')).take(6).join(' ');
  final name = (words.length > 50 ? words.substring(0, 50) : words).trim();
  return name.isEmpty ? 'My Website' : name;
}

/// reactSitePromptFrom(): each POST stands alone, so earlier turns ride inside the prompt.
String reactSitePromptFrom(List<ChatTurn> conversation, String input) {
  if (conversation.isEmpty) return input;
  final earlier = conversation.map((t) => '${t.fromUser ? 'Me' : 'You'}: ${t.text}').join('\n');
  return 'Our conversation so far:\n$earlier\n\nMy new message: $input';
}

class BuilderLauncher {
  BuilderLauncher(this._api);

  final ApiClient _api;

  bool isReactMode(String modeId) => _reactBuilders.containsKey(modeId);

  /// Website, mobile app and funnel. [conversation] is every earlier turn.
  Future<LaunchResult> launchReact(String modeId, String input, {String? model, List<ChatTurn> conversation = const []}) async {
    final builder = _reactBuilders[modeId];
    if (builder == null) return LaunchFailed('Unknown builder mode'.tr);
    try {
      final data = await _api.post(builder.root, body: {
        'name': reactSiteNameFrom(input),
        'prompt': reactSitePromptFrom(conversation, input),
        'model': ?model,
      });
      if (data is! Map) return LaunchFailed('Something went wrong. Please try again.'.tr);
      final record = data[builder.recordKey];
      final slug = record is Map ? record['slug']?.toString() : null;
      if (slug != null && slug.isNotEmpty) {
        return LaunchCreated('${builder.builderPath}/${Uri.encodeComponent(slug)}');
      }
      final reply = data['reply'];
      if (reply is String && reply.trim().isNotEmpty) return LaunchReply(reply);
      return LaunchFailed('The server did not return a project. Please try again.'.tr);
    } on ApiException catch (e) {
      return LaunchFailed(e.message);
    }
  }

  /// App Converter: POST /app-converters { url } → { app }.
  Future<LaunchResult> launchConverter(String address) async {
    final url = RegExp(r'^https?://', caseSensitive: false).hasMatch(address.trim())
        ? address.trim()
        : 'https://${address.trim()}';
    try {
      final data = await _api.post('/app-converters', body: {'url': url}, fallback: 'Could not read that website.'.tr);
      final body = data is Map && data['data'] is Map ? data['data'] as Map : data;
      final app = body is Map ? body['app'] : null;
      final slug = app is Map ? app['slug']?.toString() : null;
      if (slug == null || slug.isEmpty) return LaunchFailed('The server answered without an app. Please try again.'.tr);
      return LaunchCreated('/react-app-converter/${Uri.encodeComponent(slug)}');
    } on ApiException catch (e) {
      return LaunchFailed(e.message);
    }
  }
}

final builderLauncherProvider = Provider<BuilderLauncher>((ref) => BuilderLauncher(ref.watch(apiClientProvider)));

/// AppConverterStart.jsx's progress steps, advanced every 1.4 s while reading.
const converterSteps = [
  /*tr*/ 'Opening your website',
  /*tr*/ 'Finding your logo and brand colours',
  /*tr*/ 'Turning your menu into tabs',
  /*tr*/ 'Checking it’s ready for the stores',
];
