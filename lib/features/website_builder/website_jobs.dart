import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/i18n/i18n.dart';
import 'website_builder_api.dart';

/// useCloneUrl.js.
const cloneDefaultPages = 5;
const clonePageLimit = 100;

/// useBuildWebsite.js MAX_PAGES_PER_SITE.
const maxPagesPerSite = 8;

/// Paths the cloning service refuses.
const _blockedPaths = ['/login', '/signin', '/auth', '/checkout', '/payment', '/wp-admin'];

/// normalizeCloneUrl: "acme.com" with a scheme, or '' when it's no address.
String normalizeCloneUrl(String raw) {
  final value = raw.trim();
  if (value.isEmpty || value.contains(RegExp(r'\s'))) return '';
  final url = Uri.tryParse(RegExp('^https?://', caseSensitive: false).hasMatch(value) ? value : 'https://$value');
  if (url == null || !url.host.contains('.')) return '';
  return (url.path.isEmpty ? url.replace(path: '/') : url).toString();
}

/// CloneUrlDialog's handleSubmit checks: the problem, or null.
String? cloneProblem(String url, String maxPages) {
  final normalized = normalizeCloneUrl(url);
  if (normalized.isEmpty) return 'Enter a valid website address, e.g. https://acme.com'.tr;
  final path = Uri.parse(normalized).path.toLowerCase();
  if (_blockedPaths.any(path.contains)) {
    return "Login, checkout and admin pages can't be cloned. Try the site's home page instead.".tr;
  }
  final n = maxPages.trim().isEmpty ? cloneDefaultPages : int.tryParse(maxPages);
  if (n == null || n < 1 || n > clonePageLimit) return 'Choose between 1 and {limit} pages.'.trf({'limit': clonePageLimit});
  return null;
}

/// 'm:ss'.
String formatElapsed(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

/// One open clone or build dialog's job: useAriziyJob.js, with useCloneUrl.js
/// and useBuildWebsite.js on top. Nothing starts until the person asks for it,
/// and closing stops listening (the work can't be cancelled at the other end).
class WebsiteJob extends ChangeNotifier {
  WebsiteJob.clone(this._api, {this.onError})
      : _path = '/api/website-clone',
        _clones = true,
        websiteName = '',
        existingPages = const [];

  WebsiteJob.build(this._api, {this.websiteName = '', this.existingPages = const [], this.onError})
      : _path = '/api/website-build',
        _clones = false;

  final WebsiteJobsApi _api;
  final String _path;
  final bool _clones;
  final String websiteName;
  final List<String> existingPages;
  final void Function(String message)? onError;

  static Duration pollInterval = const Duration(seconds: 4);
  static const _timeout = Duration(minutes: 5);

  /// idle | starting | queued | processing | done | failed
  String status = 'idle';
  String error = '';
  Duration elapsed = Duration.zero;

  /// The finished answer: `{ source, site, reply, … }`.
  Map result = const {};
  List<Map<String, dynamic>> pages = const [];

  /// Pages of the site a build hasn't written yet.
  List<String> remainingPages = const [];

  /// The page being written now, in a build of several.
  ({int current, int total, String pagename})? progress;
  int maxPages = cloneDefaultPages;

  bool _closed = false;
  Timer? _tick;

  bool get running => const {'starting', 'queued', 'processing'}.contains(status);
  bool get done => status == 'done' && pages.isNotEmpty;

  @override
  void dispose() {
    _closed = true;
    _tick?.cancel();
    super.dispose();
  }

  void _set(String next) {
    if (_closed) return;
    status = next;
    notifyListeners();
  }

  void _fail(String message) {
    if (_closed) return;
    error = message;
    _set('failed');
    onError?.call(message);
  }

  /// Creates one job and waits for it. Null when it failed or was abandoned.
  Future<Map?> _run(Map<String, dynamic> body) async {
    error = '';
    elapsed = Duration.zero;
    _set('starting');
    final clock = Stopwatch()..start();
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      elapsed += const Duration(seconds: 1);
      _set(status);
    });
    try {
      final ({bool ok, Map body}) created;
      try {
        created = await _api.start(_path, body, signed: _clones);
      } catch (_) {
        _fail(_clones ? 'Could not reach the cloning service.'.tr : 'Could not reach the service.'.tr);
        return null;
      }
      if (_closed) return null;
      // A provider that works at once answers with the result, not a job.
      if (created.body['status'] == 'done' && created.body['pages'] is List) return created.body;
      if (created.body['status'] == 'failed') {
        _fail(firstText([created.body['error'], 'The clone failed.'.tr]));
        return null;
      }
      final id = firstText([created.body['jobId']]);
      if (!created.ok || id.isEmpty) {
        _fail(firstText([created.body['error'], _clones ? 'Could not start the clone.'.tr : 'Could not start that job.'.tr]));
        return null;
      }
      _set(firstText([created.body['status'], 'queued']));

      while (true) {
        await Future<void>.delayed(pollInterval);
        if (_closed) return null;
        final ({bool ok, Map body}) answer;
        try {
          answer = await _api.poll(_path, id);
        } catch (_) {
          _fail(_clones
              ? 'Lost connection while cloning. Check your network and retry.'.tr
              : 'Lost connection. Check your network and try again.'.tr);
          return null;
        }
        if (_closed) return null;
        if (!answer.ok) {
          _fail(firstText(
              [answer.body['error'], _clones ? "Could not check the clone's progress.".tr : 'Could not check on that job.'.tr]));
          return null;
        }
        switch (answer.body['status']) {
          case 'failed':
            _fail(firstText([answer.body['error'], _clones ? 'The clone failed.'.tr : 'That job failed.'.tr]));
            return null;
          case 'done':
            return answer.body;
        }
        if (clock.elapsed > _timeout) {
          _fail(_clones
              ? 'The clone is taking longer than expected. It may still finish — try again in a few minutes.'.tr
              : 'This is taking longer than expected. It may still finish — try again in a few minutes.'.tr);
          return null;
        }
        _set(firstText([answer.body['status'], 'processing']));
      }
    } finally {
      _tick?.cancel();
    }
  }

  static List<Map<String, dynamic>> _pagesOf(Map body) => [
        for (final p in body['pages'] is List ? body['pages'] as List : const [])
          if (p is Map) Map<String, dynamic>.from(p),
      ];

  Future<void> startClone(String url, int max) async {
    if (running) return;
    maxPages = max;
    pages = const [];
    final answer = await _run({'url': normalizeCloneUrl(url), 'maxPages': max});
    if (answer == null || _closed) return;
    result = answer;
    pages = _pagesOf(answer);
    // The web shows its empty form again with nothing said.
    pages.isEmpty ? _fail('The clone returned no pages.'.tr) : _set('done');
  }

  /// startBuild: the page described, then each page the answer says is still
  /// missing, one job each. Stops at the first failure, keeping what was built.
  Future<void> startBuild(String prompt) async {
    if (running) return;
    pages = const [];
    final first = await _run({'prompt': prompt, 'websiteName': websiteName, 'existingPages': existingPages});
    if (first == null || _closed) return;
    result = first;
    pages = _pagesOf(first);
    final room = maxPagesPerSite - pages.length;
    remainingPages = [
      for (final p in first['remainingPages'] is List ? first['remainingPages'] as List : const []) '$p',
    ].take(room < 0 ? 0 : room).toList();

    while (remainingPages.isNotEmpty) {
      final pagename = remainingPages.first;
      progress = (current: pages.length + 1, total: pages.length + remainingPages.length, pagename: pagename);
      final next = await _run({
        'prompt': 'Build the $pagename page for this website. Keep the same brand, palette, navigation and tone as the pages already built.',
        'websiteName': firstText([first['websiteName'], websiteName]),
        // Every page built so far, so the nav it writes matches the real set.
        'existingPages': [...existingPages, ...pages.map(clonedPageName)],
      });
      if (_closed) return;
      if (next == null) break;
      pages = [...pages, ..._pagesOf(next)];
      remainingPages = remainingPages.skip(1).toList();
    }
    progress = null;
    _set('done');
  }
}
