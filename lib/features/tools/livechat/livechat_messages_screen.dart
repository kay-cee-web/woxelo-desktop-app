import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/navigation/app_links.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../core/widgets/popover.dart';
import '../../projects/widgets/react_project_card.dart' show SpinIcon, Tw, twText;
import '../../shell/page_frame.dart';
import 'livechat_api.dart';
import 'livechat_ui.dart';

/// livechat/messages/[id]/page.jsx — the agent inbox for one widget:
/// conversations polled every 10s, the open conversation every 5s, send with
/// attachments, inline edit/delete within 5 minutes, in-chat search, the AI
/// reply panel and close-session.

const _emojiGroups = [
  (/*tr*/ 'Smileys', ['😀', '😂', '😍', '😎', '🤔', '😢', '😡', '🥳', '😴', '🤗', '😏', '🙄', '😬', '🥺', '😤', '🤩', '😇', '🤭', '😑', '🫡']),
  (/*tr*/ 'Gestures', ['👍', '👎', '👋', '🤝', '✌️', '🤞', '👏', '🙌', '🤜', '💪', '☝️', '👌', '🫶', '🤙', '✋', '🖐️', '👈', '👉', '🫵', '🙏']),
  (/*tr*/ 'Objects', ['❤️', '🔥', '⭐', '💯', '✅', '❌', '🚀', '💡', '🎉', '🎊', '💰', '📞', '📧', '🔔', '📌', '🏆', '🎯', '💬', '🛡️', '⚡']),
];

const _soundKey = 'livechat_sound_enabled';
const _attachExtensions = [
  'jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'svg', 'avif', 'heic', //
  'pdf', 'doc', 'docx', 'xls', 'xlsx', 'txt', 'zip',
];

// ── Helpers ──────────────────────────────────────────────────────────────────

/// formatTime: today → `09:05 AM`, 1 day → Yesterday, < 7 → `Mon`, else `Nov 3`
/// (whole 24h periods, as the page computes it).
String lcFormatTime(String? dateStr, {DateTime? now}) {
  if (dateStr == null || dateStr.isEmpty) return '';
  final d = DateTime.tryParse(dateStr)?.toLocal();
  if (d == null) return 'Invalid Date'.tr;
  final n = now ?? DateTime.now();
  final diffDays = (n.difference(d).inMilliseconds / 86400000).floor();
  if (diffDays == 0) return DateFormat('hh:mm a').format(d);
  if (diffDays == 1) return 'Yesterday'.tr;
  if (diffDays < 7) return DateFormat('EEE').format(d);
  return DateFormat('MMM d').format(d);
}

String _formatFullDate(String? dateStr) {
  if (dateStr == null || dateStr.isEmpty) return '';
  final d = DateTime.tryParse(dateStr)?.toLocal();
  return d == null ? 'Invalid Date'.tr : DateFormat('EEEE, MMMM d, y').format(d);
}

String _dateKey(String? s) {
  final d = s == null ? null : DateTime.tryParse(s)?.toLocal();
  return d == null ? 'Invalid Date' : '${d.year}-${d.month}-${d.day}';
}

bool _canEditOrDelete(LcMessage m) {
  final d = m.created;
  return d != null && DateTime.now().difference(d).inMilliseconds <= 5 * 60 * 1000;
}

final _imageExt = RegExp(r'\.(jpe?g|png|gif|webp|avif|svg|bmp)$', caseSensitive: false);

/// getFileUrls: `file` as a JSON array string, an array, a plain URL, or absent.
List<String> lcFileUrls(LcMessage m) {
  if (m.localFiles.isNotEmpty) return m.localFiles;
  final raw = m.file;
  if (raw == null || raw == '' || raw == false) return const [];
  if (raw is List) return raw.where((e) => e != null && e != '').map((e) => '$e').toList();
  if (raw is String) {
    try {
      final parsed = jsonDecode(raw);
      if (parsed is List) return parsed.where((e) => e != null && e != '').map((e) => '$e').toList();
      if (parsed is String) return [parsed];
    } catch (_) {
      return [raw];
    }
  }
  return const [];
}

String _fileName(String url) {
  try {
    return Uri.decodeComponent(url.split(RegExp(r'[\\/]')).last.split('?').first);
  } catch (_) {
    return 'Attachment'.tr;
  }
}

final _urlRe = RegExp(r'''(\bhttps?://[^\s<>"')\]]+|\bwww\.[^\s<>"')\]]+)''', caseSensitive: false);
final _trailingPunct = RegExp(r'[.,;:!?)\]]+$');

class _Item {
  const _Item.date(this.label, this.key) : msg = null;
  const _Item.message(LcMessage this.msg)
      : label = '',
        key = '';
  final LcMessage? msg;
  final String label;
  final String key;
  bool get isDate => msg == null;
}

List<_Item> _groupByDate(List<LcMessage> messages) {
  final out = <_Item>[];
  String? last;
  for (final m in messages) {
    final k = _dateKey(m.createdAt);
    if (k != last) {
      out.add(_Item.date(_formatFullDate(m.createdAt), 'date-$k'));
      last = k;
    }
    out.add(_Item.message(m));
  }
  return out;
}

class _PendingFile {
  const _PendingFile(this.path, this.name, this.size);
  final String path;
  final String name;
  final int size;
  bool get isImage => _imageExt.hasMatch(name);
}

// ── Screen ───────────────────────────────────────────────────────────────────

class LiveChatMessagesScreen extends ConsumerStatefulWidget {
  const LiveChatMessagesScreen({super.key, required this.id});

  final String id;

  @override
  ConsumerState<LiveChatMessagesScreen> createState() => _LiveChatMessagesScreenState();
}

class _LiveChatMessagesScreenState extends ConsumerState<LiveChatMessagesScreen> {
  List<LcSession> _sessions = const [];
  LcSession? _active;
  List<LcMessage> _messages = const [];
  final _input = TextEditingController();
  final _inputFocus = FocusNode(debugLabel: 'livechat composer');
  bool _sending = false;
  bool _loadingMessages = false;
  final _sidebarSearch = TextEditingController();
  (num, num, num)? _counts;
  String _countError = '';
  bool _showMobileList = true;
  List<_PendingFile> _pendingFiles = const [];
  Object? _editingMsgId;
  bool _showChatSearch = false;
  bool _showAiPanel = false;
  String? _highlightId;
  String _highlightQuery = '';
  bool _showScrollBtn = false;
  bool _nearBottom = true;
  String? _voiceError;
  late bool _soundEnabled;

  Set<String>? _knownIds;
  final _scroll = ScrollController();
  final _msgKeys = <String, GlobalKey>{};
  Timer? _sessionsTimer;
  Timer? _countsTimer;
  Timer? _messagesTimer;
  final _oneShots = <Timer>[];

  LiveChatApi get _api => ref.read(liveChatApiProvider);
  bool get _isClosed => _active?.isClosed ?? false;

  @override
  void initState() {
    super.initState();
    _soundEnabled = (_prefs?.getString(_soundKey) ?? 'true') == 'true';
    _scroll.addListener(_onScroll);
    _fetchSessions();
    _sessionsTimer = Timer.periodic(const Duration(seconds: 10), (_) => _fetchSessions());
    _fetchCounts();
    _countsTimer = Timer.periodic(const Duration(seconds: 10), (_) => _fetchCounts());
  }

  SharedPreferences? get _prefs {
    try {
      return ref.read(sharedPreferencesProvider);
    } catch (_) {
      return null;
    }
  }

  @override
  void dispose() {
    _sessionsTimer?.cancel();
    _countsTimer?.cancel();
    _messagesTimer?.cancel();
    for (final t in _oneShots) {
      t.cancel();
    }
    _input.dispose();
    _inputFocus.dispose();
    _sidebarSearch.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _later(Duration d, VoidCallback f) => _oneShots.add(Timer(d, () {
        if (mounted) f();
      }));

  void _toggleSound() {
    setState(() => _soundEnabled = !_soundEnabled);
    try {
      _prefs?.setString(_soundKey, '$_soundEnabled');
    } catch (_) {}
  }

  /// useNotifications().notify: the bell when sound is on. The desktop has no
  /// page-hidden Notification to raise, so only the sound plays.
  void _notify(String title, String body) {
    if (_soundEnabled) SystemSound.play(SystemSoundType.alert);
  }

  // ── Scroll ─────────────────────────────────────────────────────────────────

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final dist = _scroll.position.maxScrollExtent - _scroll.position.pixels;
    final near = dist < 120;
    _nearBottom = near;
    if (_showScrollBtn != !near) setState(() => _showScrollBtn = !near);
  }

  void _scrollToBottom() {
    _animateToEnd();
    setState(() => _showScrollBtn = false);
    _nearBottom = true;
  }

  void _animateToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.animateTo(_scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
    });
  }

  void _setMessages(List<LcMessage> next) {
    setState(() => _messages = next);
    if (_nearBottom) _animateToEnd();
  }

  void _scrollToHit(String? id) {
    if (id == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _msgKeys[id]?.currentContext;
      if (ctx != null) Scrollable.ensureVisible(ctx, alignment: .5, duration: const Duration(milliseconds: 300));
    });
  }

  // ── Data ───────────────────────────────────────────────────────────────────

  Future<void> _fetchSessions() async {
    try {
      final list = await _api.fetchSessions(widget.id);
      if (!mounted) return;
      setState(() {
        _sessions = list;
        final active = _active;
        if (active != null) {
          final u = list.where((s) => s.idKey == active.idKey).firstOrNull;
          if (u != null) _active = u;
        }
      });
    } catch (e) {
      debugPrint('Sessions fetch: $e');
    }
  }

  Future<void> _fetchCounts() async {
    try {
      final body = await _api.messageCount(livechatId: widget.id);
      if (!mounted) return;
      if (body['status'] == false) {
        setState(() => _countError = [lcStr(body['message']), lcStr(body['error'])].whereType<String>().join(' — '));
        return;
      }
      final d = body['data'] is Map ? body['data'] as Map : const {};
      setState(() {
        _counts = (lcNum(d['unread_messages']), lcNum(d['total_messages']), lcNum(d['open_chats']));
        _countError = '';
      });
    } on LcHttpError catch (e) {
      if (!mounted) return;
      setState(() => _countError = [
            if (e.status != null) '${e.status}',
            e.str('message') ?? lcStr(e.message),
            e.str('error'),
          ].whereType<String>().join(': '));
    }
  }

  Future<void> _fetchMessages(LcSession session, {bool silent = false}) async {
    if (!silent) setState(() => _loadingMessages = true);
    try {
      final server = await _api.fetchMessages(widget.id, session.sessionRef);
      if (!mounted) return;
      final known = _knownIds;
      if (known != null) {
        final fresh = server.where((m) => m.sender == 'visitor' && !known.contains(m.idKey)).toList();
        if (fresh.isNotEmpty) {
          final last = fresh.last;
          final body = last.message ?? '';
          _notify('New message from ${last.sessionName ?? last.visitorId ?? 'Visitor'}',
              body.length > 80 ? body.substring(0, 80) : body);
        }
      }
      _knownIds = server.map((m) => m.idKey).toSet();
      final sids = _knownIds!;
      final local = _messages
          .where((m) => (m.localStatus == LcMsgStatus.sending || m.localStatus == LcMsgStatus.failed) && !sids.contains(m.idKey))
          .toList();
      var merged = [...server, ...local];
      final editingId = _editingMsgId;
      if (editingId != null) {
        merged = [for (final m in merged) m.idKey == '$editingId' ? m.copyWith(editing: true) : m];
      }
      _setMessages(merged);
    } catch (e) {
      debugPrint('Messages fetch: $e');
    } finally {
      if (!silent && mounted) setState(() => _loadingMessages = false);
    }
  }

  void _selectSession(LcSession s) {
    final changed = _active?.idKey != s.idKey;
    setState(() {
      _active = s;
      _showMobileList = false;
    });
    if (!changed) return;
    _knownIds = null;
    _nearBottom = true;
    setState(() {
      _messages = const [];
      _showScrollBtn = false;
    });
    _fetchMessages(s);
    _messagesTimer?.cancel();
    _messagesTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      final a = _active;
      if (a != null) _fetchMessages(a, silent: true);
    });
  }

  // ── Send ───────────────────────────────────────────────────────────────────

  void _update(Object id, LcMessage Function(LcMessage) f) =>
      setState(() => _messages = [for (final m in _messages) m.idKey == '$id' ? f(m) : m]);

  Future<void> _doSend(String? text, {Object? tmpId, List<_PendingFile> files = const []}) async {
    final session = _active!;
    final oid = tmpId ?? 'tmp-${DateTime.now().millisecondsSinceEpoch}';
    if (tmpId == null) {
      final localFiles = files.map((f) => f.path).toList();
      _nearBottom = true;
      _setMessages([
        ..._messages,
        LcMessage(
          id: oid,
          message: (text == null || text.isEmpty) ? null : text,
          file: localFiles.isEmpty ? null : localFiles,
          sender: 'user',
          isRead: 0,
          createdAt: DateTime.now().toUtc().toIso8601String(),
          localStatus: LcMsgStatus.sending,
          localFiles: localFiles,
        ),
      ]);
    } else {
      _update(tmpId, (m) => m.copyWith(localStatus: LcMsgStatus.sending, errorText: null));
    }
    try {
      await _api.storeMessage({
        'livechat_id': widget.id,
        'session_ref': session.sessionRef,
        'visitor_id': session.visitorId ?? lcStr(session.lastMessage?['visitor_id']) ?? '',
        'website_url': session.websiteUrl ?? '',
        'content': text ?? 'null',
        'message_type': files.isNotEmpty ? 'file' : 'text',
        'sender': 'user',
      }, files.map((f) => f.path).toList());
      if (!mounted) return;
      _update(oid, (m) => m.copyWith(localStatus: LcMsgStatus.sent));
      _later(const Duration(milliseconds: 800), () {
        final a = _active;
        if (a != null) _fetchMessages(a, silent: true);
      });
    } on LcHttpError catch (e) {
      if (!mounted) return;
      final msg = e.str('message') ?? e.str('error') ?? 'Message failed to send.'.tr;
      _update(oid, (m) => m.copyWith(localStatus: LcMsgStatus.failed, errorText: msg));
    }
  }

  Future<void> _handleSend([String? overrideText]) async {
    final text = (overrideText ?? _input.text).trim();
    final files = _pendingFiles;
    if ((text.isEmpty && files.isEmpty) || _active == null || _sending || _isClosed) return;
    setState(() {
      _sending = true;
      _pendingFiles = const [];
    });
    _input.clear();
    await _doSend(text, files: files);
    if (!mounted) return;
    setState(() => _sending = false);
    _inputFocus.requestFocus();
  }

  // ── Edit / delete ──────────────────────────────────────────────────────────

  void _startEditing(LcMessage msg) {
    _editingMsgId = msg.id;
    setState(() => _messages = [for (final m in _messages) m.copyWith(editing: m.idKey == msg.idKey)]);
  }

  Future<void> _saveEdit(LcMessage msg, String? newText) async {
    _editingMsgId = null;
    if (newText == null) {
      _update(msg.id, (m) => m.copyWith(editing: false));
      return;
    }
    final previous = msg.message;
    final wasEdited = msg.edited;
    _update(msg.id, (m) => m.copyWith(message: newText, edited: true, editing: false));
    try {
      await _api.editMessage(msg.id, {
        'content': newText,
        'session_ref': _active?.sessionRef ?? '',
        'livechat_id': widget.id,
      });
      _later(const Duration(milliseconds: 500), () {
        final a = _active;
        if (a != null) _fetchMessages(a, silent: true);
      });
    } catch (_) {
      if (mounted) _update(msg.id, (m) => m.copyWith(message: previous, edited: wasEdited));
    }
  }

  Future<void> _delete(LcMessage msg) async {
    _update(msg.id, (m) => m.copyWith(deleted: true));
    try {
      await _api.deleteMessage(msg.id, {'session_ref': _active?.sessionRef ?? '', 'livechat_id': widget.id});
    } catch (_) {
      if (mounted) _update(msg.id, (m) => m.copyWith(deleted: false));
    }
  }

  Future<void> _closeSession() async {
    try {
      await _api.closeSession({'session_ref': _active?.sessionRef ?? '', 'livechat_id': widget.id});
      _fetchSessions();
    } catch (e) {
      debugPrint('Close session: $e');
    }
  }

  // ── Composer extras ────────────────────────────────────────────────────────

  void _insertEmoji(String emoji) {
    final v = _input.value;
    final sel = v.selection.isValid ? v.selection : TextSelection.collapsed(offset: v.text.length);
    final text = v.text.replaceRange(sel.start, sel.end, emoji);
    _input.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: sel.start + emoji.length));
    _inputFocus.requestFocus();
    setState(() {});
  }

  Future<void> _pickFiles() async {
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: _attachExtensions);
    final picked = [
      for (final f in files)
        if (f.path != null) _PendingFile(f.path!, f.name, await f.length()),
    ];
    if (picked.isNotEmpty && mounted) setState(() => _pendingFiles = [..._pendingFiles, ...picked]);
  }

  /// The page's voice-to-text (Web Speech API / on-device Whisper) has no
  /// desktop equivalent; the mic reports that the way the hook reports errors.
  void _toggleRecording() => setState(() => _voiceError = 'Voice input is not available in the desktop app.'.tr);

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final width = MediaQuery.sizeOf(context).width;
    final sm = width >= 640;
    final height = math.max(500.0, MediaQuery.sizeOf(context).height - 200);
    final border = dark ? Tw.darkBorder : Lc.lightBorder;

    final q = _sidebarSearch.text.toLowerCase();
    final filtered = _sessions
        .where((s) =>
            s.displayName.toLowerCase().contains(q) ||
            (lcStr(s.lastMessage?['message']) ?? '').toLowerCase().contains(q) ||
            (s.country ?? '').toLowerCase().contains(q))
        .toList();
    final grouped = _groupByDate(_messages);

    final showSidebar = sm || !(_active != null && !_showMobileList);
    final showChat = sm || !(_active == null || _showMobileList);
    final sidebarWidth = width >= 768 ? 340.0 : (sm ? 320.0 : null);

    final sidebar = Container(
      width: sidebarWidth,
      decoration: BoxDecoration(border: Border(right: BorderSide(color: border))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: border))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Text('Conversations'.tr, style: twText(14, weight: FontWeight.w600, color: dark ? Lc.darkBold : Tw.gray900)),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: dark ? Tw.primary900.withValues(alpha: .3) : Tw.primary50,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text('${_sessions.length}',
                    style: twText(12, weight: FontWeight.w700, color: dark ? Tw.primary400 : Tw.primary700)),
              ),
            ]),
            const SizedBox(height: 12),
            LcInput(
              controller: _sidebarSearch,
              tone: LcInputTone.soft,
              radius: 12,
              fontSize: 12,
              prefixIcon: LucideIcons.search,
              prefixColor: dark ? Lc.darkText : Lc.lightText,
              prefixLeft: 12,
              prefixGap: 10,
              padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
              placeholder: 'Search conversations…'.tr,
              hintColor: dark ? Lc.darkText : Lc.lightText,
              textColor: dark ? Lc.darkBold : Tw.gray800,
              onChanged: (_) => setState(() {}),
              suffix: _sidebarSearch.text.isEmpty
                  ? null
                  : LcFocusable(
                      tooltip: 'Clear search'.tr,
                      onActivate: () => setState(_sidebarSearch.clear),
                      builder: (hover, focused) =>
                          Icon(LucideIcons.x, size: 14, color: hover ? Tw.gray600 : (dark ? Lc.darkText : Lc.lightText)),
                    ),
            ),
          ]),
        ),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Icon(LucideIcons.messageSquare, size: 32, color: dark ? Tw.darkBorder : Lc.lightBorder),
                      const SizedBox(height: 12),
                      Text(q.isNotEmpty ? 'No conversations match.'.tr : 'No conversations yet.'.tr,
                          style: twText(12, color: dark ? Lc.darkText : Lc.lightText)),
                    ]),
                  ),
                )
              : ListView(children: [
                  for (final s in filtered)
                    _SessionItem(
                      key: ValueKey('s-${s.idKey}'),
                      session: s,
                      active: _active?.idKey == s.idKey,
                      onTap: () => _selectSession(s),
                    ),
                ]),
        ),
      ]),
    );

    final chat = _active == null ? const _WelcomeState() : _chatArea(grouped, sm);

    final panel = Container(
      height: height,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: dark ? Tw.darkCard : Tw.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
        boxShadow: Tw.shadowSm,
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (showSidebar) sidebarWidth == null ? Expanded(child: sidebar) : sidebar,
        if (showChat) Expanded(child: chat),
      ]),
    );

    return PageFrame(children: [
      _header(sm),
      const SizedBox(height: 16),
      panel,
      const SizedBox(height: 16),
    ]);
  }

  Widget _header(bool sm) {
    final dark = context.isDark;
    final counts = _counts;
    final chip = twText(12, weight: FontWeight.w500);
    return Row(children: [
      _IconBtn(
        icon: LucideIcons.arrowLeft,
        size: 20,
        tooltip: 'Back to widgets'.tr,
        padding: 6,
        radius: 8,
        color: dark ? Lc.darkText : Lc.lightText,
        hoverBg: dark ? Tw.darkCard : Lc.lightBg,
        onTap: () => context.go('/livechat'),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Text('Live Chat Messages'.tr, style: twText(24, lineHeight: 32, weight: FontWeight.w700, color: dark ? Lc.darkBold : Tw.gray900)),
      ),
      if (_countError.isNotEmpty) ...[
        Tooltip(
          message: _countError,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 260),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: dark ? Tw.red900.withValues(alpha: .2) : Tw.red50,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: dark ? Tw.red800 : Tw.red200),
            ),
            child: Text('Count failed: {error}'.trf({'error': _countError}),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: chip.copyWith(color: dark ? Tw.red400 : Tw.red700)),
          ),
        ),
        const SizedBox(width: 8),
      ],
      if (counts != null && sm) ...[
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: counts.$1 > 0 ? (dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50) : (dark ? Tw.gray800 : Tw.gray100),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
                color: counts.$1 > 0 ? (dark ? Lc.primary800 : Lc.primary200) : (dark ? Tw.gray700 : Tw.gray200)),
          ),
          child: Text('{count} unread'.trf({'count': _n(counts.$1)}),
              style: chip.copyWith(
                fontWeight: counts.$1 > 0 ? FontWeight.w700 : FontWeight.w500,
                color: counts.$1 > 0 ? (dark ? Tw.primary400 : Tw.primary700) : (dark ? Tw.gray400 : Tw.gray500),
              )),
        ),
        const SizedBox(width: 8),
        Text('{open} open · {total} total'.trf({'open': _n(counts.$3), 'total': _n(counts.$2)}), style: chip.copyWith(color: dark ? Tw.gray400 : Tw.gray500)),
        const SizedBox(width: 8),
      ],
      if (_active != null && sm) ...[
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: _isClosed ? (dark ? Tw.gray800 : Tw.gray100) : (dark ? Lc.green900.withValues(alpha: .2) : Lc.green50),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: _isClosed ? (dark ? Tw.gray700 : Tw.gray200) : (dark ? Lc.green800 : Lc.green200)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (_isClosed)
              const _Dot(size: 6, color: Tw.gray400)
            else
              const LcPulse(child: _Dot(size: 6, color: Lc.green500)),
            const SizedBox(width: 6),
            Text(_isClosed ? 'Closed'.tr : 'Live'.tr,
                style: chip.copyWith(
                    color: _isClosed ? (dark ? Tw.gray400 : Tw.gray500) : (dark ? Lc.green400 : Lc.green700))),
          ]),
        ),
        const SizedBox(width: 8),
      ],
      _IconBtn(
        icon: _soundEnabled ? LucideIcons.bell : LucideIcons.bellOff,
        tooltip: _soundEnabled ? 'Mute new-message sound'.tr : 'Unmute new-message sound'.tr,
        padding: 8,
        radius: 8,
        color: _soundEnabled ? Tw.primary600 : Lc.lightText,
        hoverBg: _soundEnabled ? (dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50) : (dark ? Tw.darkCard : Lc.lightBg),
        onTap: _toggleSound,
      ),
      const SizedBox(width: 8),
      _IconBtn(
        icon: LucideIcons.refreshCw,
        tooltip: 'Refresh conversations'.tr,
        padding: 8,
        radius: 8,
        color: dark ? Lc.darkText : Lc.lightText,
        hoverBg: dark ? Tw.darkCard : Lc.lightBg,
        onTap: _fetchSessions,
      ),
    ]);
  }

  Widget _chatArea(List<_Item> grouped, bool sm) {
    final dark = context.isDark;
    final s = _active!;
    final border = dark ? Tw.darkBorder : Lc.lightBorder;
    final muted = dark ? Lc.darkText : Lc.lightText;

    final header = Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        color: dark ? Tw.darkCard : Tw.white,
        border: Border(bottom: BorderSide(color: border)),
      ),
      child: Row(children: [
        if (!sm) ...[
          _IconBtn(
            icon: LucideIcons.arrowLeft,
            tooltip: 'Conversations'.tr,
            padding: 6,
            radius: 8,
            color: muted,
            hoverBg: Lc.lightBg,
            onTap: () => setState(() => _showMobileList = true),
          ),
          const SizedBox(width: 6),
        ],
        Stack(clipBehavior: Clip.none, children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Tw.primary400, Tw.primary700]),
              boxShadow: Tw.shadow,
            ),
            child: Text(s.flag ?? s.avatarLetter, style: twText(14, weight: FontWeight.w700, color: Tw.white)),
          ),
          Positioned(
            right: -2,
            bottom: -2,
            child: Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _isClosed ? Tw.gray300 : Lc.accentGreen,
                border: Border.all(color: dark ? Tw.darkCard : Tw.white, width: 2),
              ),
            ),
          ),
        ]),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(s.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: twText(14, weight: FontWeight.w600, color: dark ? Lc.darkBold : Tw.gray900)),
            Row(children: [
              if (_isClosed) ...[
                const Icon(LucideIcons.ban, size: 12, color: Tw.gray400),
                const SizedBox(width: 6),
                Text('Session closed'.tr, style: twText(12, color: muted)),
              ] else ...[
                const _Dot(size: 6, color: Lc.accentGreen),
                const SizedBox(width: 6),
                Text('Online'.tr, style: twText(12, color: muted)),
              ],
              if (s.country != null) ...[
                const SizedBox(width: 6),
                Flexible(
                  child: Text('· ${s.flag ?? ''} ${s.country}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: twText(12, color: dark ? Tw.darkBorder : Lc.lightBorder)),
                ),
              ],
            ]),
          ]),
        ),
        _IconBtn(
          icon: LucideIcons.search,
          tooltip: 'Search in chat'.tr,
          padding: 8,
          radius: 12,
          color: muted,
          hoverColor: Tw.primary600,
          hoverBg: dark ? Tw.darkBg : Lc.lightBg,
          onTap: () => setState(() {
            _showChatSearch = true;
            _showAiPanel = false;
          }),
        ),
        const SizedBox(width: 4),
        _IconBtn(
          icon: LucideIcons.sparkles,
          tooltip: 'AI reply'.tr,
          padding: 8,
          radius: 12,
          color: _showAiPanel ? Tw.primary600 : muted,
          bg: _showAiPanel ? (dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50) : null,
          hoverColor: Tw.primary600,
          hoverBg: dark ? Tw.darkBg : Lc.lightBg,
          onTap: () => setState(() {
            _showAiPanel = !_showAiPanel;
            _showChatSearch = false;
          }),
        ),
        const SizedBox(width: 4),
        Popover(
          targetAnchor: Alignment.bottomRight,
          followerAnchor: Alignment.topRight,
          offset: const Offset(0, 4),
          anchor: (context, toggle, open) => _IconBtn(
            icon: LucideIcons.ellipsisVertical,
            tooltip: 'More options'.tr,
            padding: 8,
            radius: 12,
            color: muted,
            hoverColor: Tw.primary600,
            hoverBg: dark ? Tw.darkBg : Lc.lightBg,
            onTap: toggle,
          ),
          panel: (context, close) => _HeaderOptions(
            closed: _isClosed,
            onSearch: () {
              close();
              setState(() {
                _showChatSearch = true;
                _showAiPanel = false;
              });
            },
            onAiReply: () {
              close();
              setState(() {
                _showAiPanel = true;
                _showChatSearch = false;
              });
            },
            onCloseSession: () {
              close();
              _closeSession();
            },
          ),
        ),
      ]),
    );

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      header,
      if (_showChatSearch)
        _ChatSearchPanel(
          messages: _messages,
          onHighlight: (id, q) {
            setState(() {
              _highlightId = id;
              _highlightQuery = q ?? '';
            });
            _scrollToHit(id);
          },
          onClose: () => setState(() {
            _showChatSearch = false;
            _highlightId = null;
            _highlightQuery = '';
          }),
        ),
      Expanded(child: _messageList(grouped)),
      if (_showAiPanel)
        _AiReplyPanel(
          messages: _messages,
          generate: _api.aiReply,
          onUseReply: (t) => _handleSend(t),
          onClose: () => setState(() => _showAiPanel = false),
        ),
      if (_isClosed) _closedBanner() else _composer(),
    ]);
  }

  Widget _messageList(List<_Item> grouped) {
    final dark = context.isDark;
    final muted = dark ? Lc.darkText : Lc.lightText;
    final bg = dark ? Tw.darkBg.withValues(alpha: .3) : Lc.lightBg.withValues(alpha: .3);

    Widget content;
    if (_loadingMessages) {
      content = const Center(child: LcBounceDots());
    } else if (_messages.isEmpty) {
      content = Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(LucideIcons.messageSquare, size: 28, color: dark ? Tw.darkBorder : Lc.lightBorder),
          const SizedBox(height: 8),
          Text('No messages yet. Say hello!'.tr, style: twText(12, color: muted)),
        ]),
      );
    } else {
      final live = {for (final i in grouped) if (!i.isDate) i.msg!.idKey};
      _msgKeys.removeWhere((k, _) => !live.contains(k));
      content = LayoutBuilder(builder: (context, box) {
        final rowWidth = box.maxWidth - 40;
        final children = <Widget>[];
        for (final (i, item) in grouped.indexed) {
          if (i > 0) children.add(SizedBox(height: grouped[i - 1].isDate ? 16 : 12));
          if (item.isDate) {
            if (i == 0) children.add(const SizedBox(height: 16));
            children.add(_DateDivider(label: item.label));
            continue;
          }
          final m = item.msg!;
          final highlighted = _highlightId != null && m.idKey == _highlightId;
          children.add(AnimatedContainer(
            key: _msgKeys.putIfAbsent(m.idKey, GlobalKey.new),
            duration: const Duration(milliseconds: 300),
            decoration: BoxDecoration(
              color: highlighted ? (dark ? Lc.yellow900.withValues(alpha: .2) : Lc.yellow50) : null,
              borderRadius: BorderRadius.circular(12),
            ),
            child: _MessageBubble(
              key: ValueKey('m-${m.idKey}'),
              msg: m,
              maxWidth: rowWidth * .65,
              searchQuery: _highlightQuery,
              onRetry: m.localStatus == LcMsgStatus.failed ? () => _doSend(m.message, tmpId: m.id) : null,
              onEdit: () => _startEditing(m),
              onDelete: () => _delete(m),
              onSaveEdit: (t) => _saveEdit(m, t),
            ),
          ));
        }
        return SingleChildScrollView(
          controller: _scroll,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        );
      });
    }

    return ColoredBox(
      color: bg,
      child: Stack(children: [
        Positioned.fill(child: content),
        if (_showScrollBtn && !_loadingMessages && _messages.isNotEmpty)
          Positioned(
            right: 20,
            bottom: 16,
            child: LcFocusable(
              tooltip: 'Scroll to latest'.tr,
              onActivate: _scrollToBottom,
              builder: (hover, focused) => AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: hover ? (dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50) : (dark ? Tw.darkCard : Tw.white),
                  border: Border.all(color: dark ? Tw.darkBorder : Lc.lightBorder),
                  boxShadow: Tw.shadowLg,
                ),
                child: Icon(LucideIcons.chevronDown, size: 20, color: dark ? Tw.primary400 : Tw.primary600),
              ),
            ),
          ),
      ]),
    );
  }

  Widget _closedBanner() {
    final dark = context.isDark;
    return Container(
      padding: const EdgeInsets.only(top: 12, bottom: 16),
      decoration: BoxDecoration(
        color: dark ? Tw.darkCard : Tw.white,
        border: Border(top: BorderSide(color: dark ? Tw.darkBorder : Lc.lightBorder)),
      ),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: dark ? Tw.gray800.withValues(alpha: .6) : Tw.gray50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: dark ? Tw.gray700 : Tw.gray200),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Padding(padding: EdgeInsets.only(top: 2), child: Icon(LucideIcons.ban, size: 16, color: Tw.gray400)),
          const SizedBox(width: 12),
          Expanded(
            child: Text.rich(TextSpan(style: twText(12, color: dark ? Tw.gray400 : Tw.gray500), children: [
              TextSpan(
                  text: 'This session is closed.'.tr,
                  style: TextStyle(fontWeight: FontWeight.w600, color: dark ? Tw.gray300 : Tw.gray600)),
              const TextSpan(text: ' '),
              TextSpan(text: 'The visitor has ended the conversation.'.tr),
            ])),
          ),
        ]),
      ),
    );
  }

  Widget _composer() {
    final dark = context.isDark;
    final muted = dark ? Lc.darkText : Lc.lightText;
    final canSend = (_input.text.trim().isNotEmpty || _pendingFiles.isNotEmpty) && !_sending;
    final focused = _inputFocus.hasFocus;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: dark ? Tw.darkCard : Tw.white,
        border: Border(top: BorderSide(color: dark ? Tw.darkBorder : Lc.lightBorder)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_pendingFiles.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Wrap(children: [
              for (final (i, f) in _pendingFiles.indexed)
                _FilePreview(file: f, onRemove: () => setState(() => _pendingFiles = [..._pendingFiles]..removeAt(i))),
            ]),
          ),
        if (_voiceError != null)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Tw.amber50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Tw.amber200),
            ),
            child: Row(children: [
              const Icon(LucideIcons.circleAlert, size: 14, color: Tw.amber700),
              const SizedBox(width: 8),
              Expanded(child: Text(_voiceError!, style: twText(12, color: Tw.amber700))),
            ]),
          ),
        Focus(
          onFocusChange: (_) => setState(() {}),
          skipTraversal: true,
          canRequestFocus: false,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: dark ? Tw.darkBg : Lc.lightBg,
              borderRadius: BorderRadius.circular(16),
              boxShadow: focused ? [BoxShadow(color: Lc.ring40, spreadRadius: 2)] : null,
            ),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: _IconBtn(
                  icon: LucideIcons.paperclip,
                  tooltip: 'Attach file'.tr,
                  padding: 4,
                  radius: 6,
                  color: muted,
                  hoverColor: Tw.primary600,
                  onTap: _pickFiles,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 24),
                  child: Center(
                    child: LcInput(
                      controller: _input,
                      focusNode: _inputFocus,
                      tone: LcInputTone.bare,
                      minLines: 1,
                      maxLines: 5,
                      lineHeight: 22.75,
                      placeholder: 'Type a message… (Shift+Enter for new line)'.tr,
                      hintColor: muted,
                      textColor: dark ? Lc.darkBold : Tw.gray800,
                      onChanged: (_) => setState(() {}),
                      keyHandler: (e) {
                        if (e is KeyDownEvent &&
                            (e.logicalKey == LogicalKeyboardKey.enter || e.logicalKey == LogicalKeyboardKey.numpadEnter) &&
                            !HardwareKeyboard.instance.isShiftPressed) {
                          _handleSend();
                          return KeyEventResult.handled;
                        }
                        return KeyEventResult.ignored;
                      },
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Popover(
                  targetAnchor: Alignment.topRight,
                  followerAnchor: Alignment.bottomRight,
                  offset: const Offset(0, -8),
                  anchor: (context, toggle, open) => _IconBtn(
                    icon: LucideIcons.smile,
                    tooltip: 'Emoji'.tr,
                    padding: 4,
                    radius: 6,
                    color: open ? Tw.primary600 : muted,
                    hoverColor: Tw.primary600,
                    onTap: toggle,
                  ),
                  panel: (context, close) => _EmojiPicker(onSelect: (e) {
                    _insertEmoji(e);
                    close();
                  }),
                ),
              ),
              const SizedBox(width: 10),
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: _IconBtn(
                  icon: LucideIcons.mic,
                  tooltip: 'Voice to text'.tr,
                  padding: 6,
                  radius: 12,
                  color: muted,
                  hoverColor: Tw.primary600,
                  hoverBg: Tw.primary50,
                  onTap: _toggleRecording,
                ),
              ),
              const SizedBox(width: 10),
              LcFocusable(
                tooltip: 'Send'.tr,
                onActivate: canSend ? () => _handleSend() : null,
                cursor: canSend ? null : SystemMouseCursors.forbidden,
                builder: (hover, f) => Opacity(
                  opacity: canSend ? 1 : .4,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: hover ? Tw.primary700 : Tw.primary600,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: Tw.shadowSm,
                    ),
                    child: _sending
                        ? const _RingSpinner(size: 16)
                        : const Icon(LucideIcons.send, size: 16, color: Tw.white),
                  ),
                ),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 6),
        Text('Enter to send · Shift+Enter for new line · Hover messages for actions'.tr,
            textAlign: TextAlign.center, style: twText(10, lineHeight: 15, color: muted)),
      ]),
    );
  }
}

String _n(num v) => v is int || v == v.roundToDouble() ? '${v.round()}' : '$v';

// ── Small pieces ─────────────────────────────────────────────────────────────

class _Dot extends StatelessWidget {
  const _Dot({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      Container(width: size, height: size, decoration: BoxDecoration(color: color, shape: BoxShape.circle));
}

/// An icon-only button with the page's `p-* rounded-* hover:bg-* hover:text-*`.
class _IconBtn extends StatelessWidget {
  const _IconBtn({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    required this.color,
    this.size = 16,
    this.padding = 8,
    this.radius = 8,
    this.bg,
    this.hoverBg,
    this.hoverColor,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final Color color;
  final double size;
  final double padding;
  final double radius;
  final Color? bg;
  final Color? hoverBg;
  final Color? hoverColor;

  @override
  Widget build(BuildContext context) => LcFocusable(
        tooltip: tooltip,
        onActivate: onTap,
        builder: (hover, focused) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: EdgeInsets.all(padding),
          decoration: BoxDecoration(
            color: hover ? (hoverBg ?? bg) : bg,
            borderRadius: BorderRadius.circular(radius),
            boxShadow: focused ? [BoxShadow(color: Lc.ring40, spreadRadius: 2)] : null,
          ),
          child: Icon(icon, size: size, color: hover ? (hoverColor ?? color) : color),
        ),
      );
}

/// `border-2 border-white/40 border-t-white rounded-full animate-spin`.
class _RingSpinner extends StatefulWidget {
  const _RingSpinner({required this.size});

  final double size;

  @override
  State<_RingSpinner> createState() => _RingSpinnerState();
}

class _RingSpinnerState extends State<_RingSpinner> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 1))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(
        turns: _c,
        child: CustomPaint(size: Size.square(widget.size), painter: _RingPainter()),
      );
}

class _RingPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(1);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawOval(rect, p..color = Colors.white.withValues(alpha: .4));
    canvas.drawArc(rect, -math.pi * 3 / 4, math.pi / 2, false, p..color = Colors.white);
  }

  @override
  bool shouldRepaint(_RingPainter old) => false;
}

class _DateDivider extends StatelessWidget {
  const _DateDivider({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final line = Expanded(child: Container(height: 1, color: dark ? Tw.darkBorder : Lc.lightBorder));
    return Row(children: [
      line,
      const SizedBox(width: 12),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Text(label, style: twText(11, lineHeight: 16, weight: FontWeight.w500, color: dark ? Lc.darkText : Lc.lightText)),
      ),
      const SizedBox(width: 12),
      line,
    ]);
  }
}

class _WelcomeState extends StatelessWidget {
  const _WelcomeState();

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: dark ? Tw.primary900.withValues(alpha: .3) : Tw.primary50,
            ),
            child: const Icon(LucideIcons.messageSquare, size: 36, color: Tw.primary600),
          ),
          const SizedBox(height: 16),
          Text('Welcome to Live Chat'.tr, style: twText(16, weight: FontWeight.w600, color: dark ? Lc.darkBold : Tw.gray900)),
          const SizedBox(height: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Text('Select a conversation to start chatting.'.tr,
                textAlign: TextAlign.center, style: twText(14, color: dark ? Lc.darkText : Lc.lightText)),
          ),
        ]),
      ),
    );
  }
}

class _SessionItem extends StatelessWidget {
  const _SessionItem({super.key, required this.session, required this.active, required this.onTap});

  final LcSession session;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final s = session;
    final unread = s.isUnread;
    final closed = s.isClosed;
    final last = s.lastMessage;
    final flag = s.flag != null && s.flag != 'Unknown' ? s.flag : null;
    return LcFocusable(
      onActivate: onTap,
      builder: (hover, focused) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.fromLTRB(13, 14, 16, 14),
        decoration: BoxDecoration(
          color: active
              ? (dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50)
              : (hover || focused ? (dark ? Tw.darkCard.withValues(alpha: .5) : Lc.lightBg) : null),
          border: Border(
            left: BorderSide(color: active ? Tw.primary600 : Colors.transparent, width: 3),
            bottom: BorderSide(color: dark ? Tw.darkBorder : Lc.lightBorder),
          ),
        ),
        child: Row(children: [
          Stack(clipBehavior: Clip.none, children: [
            if (flag != null)
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Tw.primary400, Tw.primary700]),
                  boxShadow: Tw.shadowSm,
                ),
                child: Text(flag, style: twText(14, weight: FontWeight.w700, color: Tw.white)),
              )
            else
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Tw.white,
                  border: Border.all(color: Tw.black),
                ),
                child: const Icon(LucideIcons.userRound, size: 22, color: Tw.gray900),
              ),
            Positioned(
              right: -2,
              bottom: -2,
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: closed ? (dark ? Tw.gray600 : Tw.gray300) : Lc.accentGreen,
                  border: Border.all(color: dark ? Tw.darkBg : Tw.white, width: 2),
                ),
              ),
            ),
          ]),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(
                  child: Text(s.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: twText(14,
                          weight: active ? FontWeight.w600 : FontWeight.w500,
                          color: active ? (dark ? Tw.primary300 : Tw.primary700) : (dark ? Lc.darkBold : Tw.gray900))),
                ),
                const SizedBox(width: 8),
                if (closed) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: dark ? Tw.gray800 : Tw.gray100, borderRadius: BorderRadius.circular(4)),
                    child: Text('CLOSED'.tr,
                        style: twText(9, lineHeight: 12, weight: FontWeight.w700, color: Tw.gray400).copyWith(letterSpacing: .3)),
                  ),
                  const SizedBox(width: 6),
                ],
                Text(lcFormatTime(lcStr(last?['created_at']) ?? s.createdAt),
                    style: twText(10, lineHeight: 15, color: dark ? Lc.darkText : Lc.lightText)),
              ]),
              const SizedBox(height: 2),
              Row(children: [
                Expanded(
                  child: Text(lcStr(last?['message']) ?? 'No messages yet'.tr,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: twText(12,
                          weight: unread ? FontWeight.w600 : null,
                          color: unread ? (dark ? Lc.darkBold : Tw.gray800) : (dark ? Lc.darkText : Lc.lightText))),
                ),
                if (unread) ...[const SizedBox(width: 8), const _Dot(size: 8, color: Tw.primary600)],
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _HeaderOptions extends StatelessWidget {
  const _HeaderOptions({required this.closed, required this.onSearch, required this.onAiReply, required this.onCloseSession});

  final bool closed;
  final VoidCallback onSearch;
  final VoidCallback onAiReply;
  final VoidCallback onCloseSession;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    Widget item(IconData icon, String label, VoidCallback? onTap, {bool danger = false}) => LcMenuItem(
          onTap: onTap,
          builder: (h) {
            final fg = onTap == null
                ? (dark ? Tw.gray600 : Tw.gray300)
                : danger
                    ? (dark ? Tw.red400 : Tw.red600)
                    : (dark ? Lc.darkBold : Tw.gray700);
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              color: h && onTap != null
                  ? (danger ? (dark ? Tw.red900.withValues(alpha: .2) : Tw.red50) : (dark ? Tw.darkBg : Lc.lightBg))
                  : null,
              child: Row(children: [
                Icon(icon, size: 16, color: danger || onTap == null ? fg : Tw.primary600),
                const SizedBox(width: 12),
                Text(label, style: twText(14, color: fg)),
              ]),
            );
          },
        );
    return Container(
      constraints: const BoxConstraints(minWidth: 200),
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: dark ? Tw.darkCard : Tw.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: dark ? Tw.darkBorder : Lc.lightBorder),
        boxShadow: Tw.shadowXl,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: IntrinsicWidth(
          child: LcMenuPanel(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              item(LucideIcons.search, 'Search in chat'.tr, onSearch),
              item(LucideIcons.sparkles, 'Generate AI reply'.tr, onAiReply),
              Container(height: 1, margin: const EdgeInsets.symmetric(vertical: 4), color: dark ? Tw.darkBorder : Lc.lightBorder),
              item(LucideIcons.powerOff, closed ? 'Already closed'.tr : 'Close session'.tr, closed ? null : onCloseSession, danger: true),
            ]),
          ),
        ),
      ),
    );
  }
}

class _EmojiPicker extends StatefulWidget {
  const _EmojiPicker({required this.onSelect});

  final ValueChanged<String> onSelect;

  @override
  State<_EmojiPicker> createState() => _EmojiPickerState();
}

class _EmojiPickerState extends State<_EmojiPicker> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final muted = dark ? Lc.darkText : Lc.lightText;
    return Container(
      width: 288,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: dark ? Tw.darkCard : Tw.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: dark ? Tw.darkBorder : Lc.lightBorder),
        boxShadow: Tw.shadowXl,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: LcMenuPanel(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: dark ? Tw.darkBorder : Lc.lightBorder))),
              child: Row(children: [
                for (final (i, g) in _emojiGroups.indexed)
                  Expanded(
                    child: LcFocusable(
                      onActivate: () => setState(() => _tab = i),
                      builder: (hover, focused) => Container(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          border: _tab == i ? const Border(bottom: BorderSide(color: Tw.primary600, width: 2)) : null,
                        ),
                        child: Text(g.$1.tr,
                            textAlign: TextAlign.center,
                            style: twText(12, weight: FontWeight.w500, color: _tab == i ? Tw.primary600 : muted)),
                      ),
                    ),
                  ),
              ]),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 176),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(8),
                child: LayoutBuilder(builder: (context, box) {
                  final cell = (box.maxWidth - 9 * 2) / 10;
                  return Wrap(spacing: 2, runSpacing: 2, children: [
                    for (final e in _emojiGroups[_tab].$2)
                      LcMenuItem(
                        onTap: () => widget.onSelect(e),
                        builder: (h) => Container(
                          width: cell,
                          height: 28,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: h ? (dark ? Tw.darkBg : Lc.lightBg) : null,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(e, style: const TextStyle(fontSize: 18, height: 1.2)),
                        ),
                      ),
                  ]);
                }),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _FilePreview extends StatelessWidget {
  const _FilePreview({required this.file, required this.onRemove});

  final _PendingFile file;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Padding(
      padding: const EdgeInsets.only(right: 8, bottom: 8),
      child: Stack(clipBehavior: Clip.none, children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: dark ? Tw.darkBg : Lc.lightBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: dark ? Tw.darkBorder : Lc.lightBorder),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (file.isImage)
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.file(File(file.path),
                    width: 40, height: 40, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox(width: 40, height: 40)),
              )
            else
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(LucideIcons.paperclip, size: 16, color: Tw.primary600),
              ),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 120),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(file.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: twText(12, weight: FontWeight.w500, color: dark ? Lc.darkBold : Tw.gray800)),
                Text('{size} KB'.trf({'size': (file.size / 1024).toStringAsFixed(1)}), style: twText(10, lineHeight: 15, color: Lc.lightText)),
              ]),
            ),
          ]),
        ),
        Positioned(
          top: -6,
          right: -6,
          child: LcFocusable(
            tooltip: 'Remove'.tr,
            onActivate: onRemove,
            builder: (hover, focused) => Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(shape: BoxShape.circle, color: hover ? Tw.red500 : Tw.gray500),
              child: const Icon(LucideIcons.x, size: 10, color: Tw.white),
            ),
          ),
        ),
      ]),
    );
  }
}

// ── Message bubble ───────────────────────────────────────────────────────────

class _MessageBubble extends StatefulWidget {
  const _MessageBubble({
    super.key,
    required this.msg,
    required this.maxWidth,
    required this.searchQuery,
    required this.onRetry,
    required this.onEdit,
    required this.onDelete,
    required this.onSaveEdit,
  });

  final LcMessage msg;
  final double maxWidth;
  final String searchQuery;
  final VoidCallback? onRetry;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final ValueChanged<String?> onSaveEdit;

  @override
  State<_MessageBubble> createState() => _MessageBubbleState();
}

class _MessageBubbleState extends State<_MessageBubble> {
  bool _hover = false;
  bool _menuOpen = false;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final msg = widget.msg;
    final own = msg.isOwn;
    final status = own ? msg.status : null;
    final failed = status == LcMsgStatus.failed;
    final deleted = msg.deleted;
    final files = lcFileUrls(msg);
    final muted = dark ? Lc.darkText : Lc.lightText;

    Color bubbleBg;
    Color textColor;
    Border? bubbleBorder;
    var italic = false;
    if (own) {
      if (failed) {
        bubbleBg = dark ? Tw.red900.withValues(alpha: .2) : Tw.red50;
        textColor = dark ? Tw.red300 : Tw.red700;
        bubbleBorder = Border.all(color: dark ? Tw.red800 : Tw.red200);
      } else if (deleted) {
        bubbleBg = dark ? Tw.gray800 : Tw.gray100;
        textColor = dark ? Tw.gray500 : Tw.gray400;
        italic = true;
      } else {
        bubbleBg = Tw.primary600;
        textColor = Tw.white;
      }
    } else if (deleted) {
      bubbleBg = dark ? Tw.gray800.withValues(alpha: .6) : Tw.gray50;
      textColor = dark ? Tw.gray500 : Tw.gray400;
      italic = true;
      bubbleBorder = Border.all(color: dark ? Tw.darkBorder : Lc.lightBorder);
    } else {
      bubbleBg = dark ? Tw.darkCard : Tw.white;
      textColor = dark ? Lc.darkBold : Tw.gray800;
      bubbleBorder = Border.all(color: dark ? Tw.darkBorder : Lc.lightBorder);
    }
    final radius = BorderRadius.only(
      topLeft: const Radius.circular(16),
      topRight: const Radius.circular(16),
      bottomLeft: Radius.circular(own ? 16 : 2),
      bottomRight: Radius.circular(own ? 2 : 16),
    );
    final textStyle = twText(14, lineHeight: 22.75, color: textColor).copyWith(fontStyle: italic ? FontStyle.italic : null);

    Widget bubble;
    if (msg.editing) {
      bubble = _InlineEditor(msg: msg, own: own, onDone: widget.onSaveEdit);
    } else {
      bubble = Opacity(
        opacity: status == LcMsgStatus.sending ? .6 : 1,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(color: bubbleBg, borderRadius: radius, border: bubbleBorder, boxShadow: Tw.shadowSm),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            if (deleted)
              Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(LucideIcons.ban, size: 14, color: textColor),
                const SizedBox(width: 6),
                Text('Message deleted'.tr, style: textStyle),
              ])
            else if (msg.message != null && msg.message!.isNotEmpty)
              SelectionArea(
                child: _LinkifiedText(
                  text: msg.message!,
                  query: widget.searchQuery,
                  style: textStyle,
                  own: own,
                ),
              ),
            if (!deleted && files.isNotEmpty) ...[
              if (msg.message != null && msg.message!.isNotEmpty) const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 6, children: [for (final url in files) _Attachment(url: url, own: own)]),
            ],
          ]),
        ),
      );
    }

    final meta = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(mainAxisSize: MainAxisSize.min, textDirection: own ? TextDirection.rtl : TextDirection.ltr, children: [
        Text(lcFormatTime(msg.createdAt), style: twText(10, lineHeight: 15, color: muted)),
        if (msg.edited && !deleted) ...[
          const SizedBox(width: 4),
          Text('edited'.tr, style: twText(10, lineHeight: 15, color: muted).copyWith(fontStyle: FontStyle.italic)),
        ],
        if (own) ...[const SizedBox(width: 4), _StatusIcon(status: status!)],
      ]),
    );

    final column = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: widget.maxWidth),
      child: Column(
        crossAxisAlignment: own ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!own) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(msg.sessionName ?? msg.visitorId ?? 'Visitor'.tr,
                  style: twText(11, lineHeight: 16, weight: FontWeight.w500, color: muted)),
            ),
            const SizedBox(height: 4),
          ],
          bubble,
          const SizedBox(height: 4),
          meta,
          if (failed) ...[
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Flexible(child: Text(msg.errorText ?? 'Failed to send.'.tr, style: twText(11, lineHeight: 16, color: Tw.red500))),
                if (widget.onRetry != null) ...[
                  const SizedBox(width: 8),
                  LcFocusable(
                    onActivate: widget.onRetry,
                    builder: (hover, focused) => Text('Retry'.tr,
                        style: twText(11,
                            lineHeight: 16,
                            weight: FontWeight.w600,
                            color: Tw.primary600,
                            decoration: hover ? TextDecoration.underline : null)),
                  ),
                ],
              ]),
            ),
          ],
        ],
      ),
    );

    final actions = _MessageActions(
      msg: msg,
      own: own,
      visible: _hover || _menuOpen,
      onOpenChanged: (v) => setState(() => _menuOpen = v),
      onCopy: () => Clipboard.setData(ClipboardData(text: msg.message ?? '')),
      onEdit: widget.onEdit,
      onDelete: widget.onDelete,
    );

    final avatarLetter = (msg.sessionName?.substring(0, 1) ?? msg.visitorId?.substring(0, 1) ?? 'V').toUpperCase();

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      // Touch: press and hold a message to show (or hide) its actions.
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onLongPress: () {
          HapticFeedback.selectionClick();
          setState(() => _hover = !_hover);
        },
        child: Row(
        mainAxisAlignment: own ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: own
            ? [
                if (!deleted && !msg.editing) ...[actions, const SizedBox(width: 6)],
                Flexible(child: column),
              ]
            : [
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Tw.primary400, Tw.primary600]),
                    ),
                    child: Text(avatarLetter, style: twText(12, weight: FontWeight.w700, color: Tw.white)),
                  ),
                ),
                const SizedBox(width: 6),
                if (!deleted) ...[actions, const SizedBox(width: 6)],
                Flexible(child: column),
              ],
        ),
      ),
    );
  }
}

/// MessageActions: the hover chevron and its Copy / Edit / Delete menu.
class _MessageActions extends StatelessWidget {
  const _MessageActions({
    required this.msg,
    required this.own,
    required this.visible,
    required this.onOpenChanged,
    required this.onCopy,
    required this.onEdit,
    required this.onDelete,
  });

  final LcMessage msg;
  final bool own;
  final bool visible;
  final ValueChanged<bool> onOpenChanged;
  final VoidCallback onCopy;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final editable = own && _canEditOrDelete(msg);
    // `self-center mb-1` beside the bubble.
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Popover(
        targetAnchor: own ? Alignment.bottomRight : Alignment.bottomLeft,
        followerAnchor: own ? Alignment.topRight : Alignment.topLeft,
        offset: const Offset(0, 4),
        onOpenChanged: onOpenChanged,
        anchor: (context, toggle, open) => LcFocusable(
          tooltip: 'Message actions'.tr,
          onActivate: toggle,
          builder: (hover, focused) => AnimatedOpacity(
            duration: const Duration(milliseconds: 150),
            opacity: visible || focused || open ? 1 : 0,
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: dark ? Tw.darkCard : Tw.white,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: dark ? Tw.darkBorder : Lc.lightBorder),
                boxShadow: Tw.shadowSm,
              ),
              child: Icon(LucideIcons.chevronDown,
                  size: 12, color: hover ? Tw.gray700 : (dark ? Lc.darkText : Lc.lightText)),
            ),
          ),
        ),
        panel: (context, close) {
          Widget item(IconData icon, String label, VoidCallback? onTap, {bool danger = false}) => LcMenuItem(
                onTap: onTap == null
                    ? null
                    : () {
                        onTap();
                        close();
                      },
                builder: (h) {
                  final fg = onTap == null
                      ? (dark ? Tw.gray600 : Tw.gray300)
                      : danger
                          ? (dark ? Tw.red400 : Tw.red600)
                          : (dark ? Lc.darkBold : Tw.gray700);
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    color: h && onTap != null
                        ? (danger ? (dark ? Tw.red900.withValues(alpha: .2) : Tw.red50) : (dark ? Tw.darkBg : Lc.lightBg))
                        : null,
                    child: Row(children: [
                      Icon(icon, size: 12, color: fg),
                      const SizedBox(width: 6),
                      Text(label, style: twText(12, color: fg)),
                      if (own && onTap == null && label != 'Copy'.tr) ...[
                        const Spacer(),
                        Text('expired'.tr, style: twText(9, lineHeight: 12, color: fg)),
                      ],
                    ]),
                  );
                },
              );
          return Container(
            width: 130,
            padding: const EdgeInsets.symmetric(vertical: 2),
            decoration: BoxDecoration(
              color: dark ? Tw.darkCard : Tw.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: dark ? Tw.darkBorder : Lc.lightBorder),
              boxShadow: Tw.shadowXl,
            ),
            child: Material(
              type: MaterialType.transparency,
              child: LcMenuPanel(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  item(LucideIcons.copy, 'Copy'.tr, onCopy),
                  if (own) ...[
                    item(LucideIcons.pen, 'Edit'.tr, editable ? onEdit : null),
                    Container(height: 1, margin: const EdgeInsets.symmetric(vertical: 2), color: dark ? Tw.darkBorder : Lc.lightBorder),
                    item(LucideIcons.trash2, 'Delete'.tr, editable ? onDelete : null, danger: true),
                  ],
                ]),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _StatusIcon extends StatelessWidget {
  const _StatusIcon({required this.status});

  final LcMsgStatus status;

  @override
  Widget build(BuildContext context) => switch (status) {
        LcMsgStatus.sending => const SpinIcon(icon: LucideIcons.loaderCircle, size: 14, color: Tw.gray300),
        LcMsgStatus.failed => const Icon(LucideIcons.circleAlert, size: 14, color: Tw.red400),
        LcMsgStatus.read => const Icon(LucideIcons.checkCheck, size: 14, color: Tw.primary400),
        LcMsgStatus.sent => const Icon(LucideIcons.check, size: 14, color: Tw.gray300),
      };
}

class _Attachment extends StatelessWidget {
  const _Attachment({required this.url, required this.own});

  final String url;
  final bool own;

  bool get _remote => url.startsWith('http://') || url.startsWith('https://');

  void _open() {
    if (_remote) {
      AppLinks.openExternal(url);
    } else {
      AppLinks.openExternal(Uri.file(url).toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_imageExt.hasMatch(url.split('?').first)) {
      final img = _remote
          ? Image.network(url, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox(width: 120, height: 80))
          : Image.file(File(url), fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox(width: 120, height: 80));
      return MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: _open,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 220, maxHeight: 180),
            child: ClipRRect(borderRadius: BorderRadius.circular(12), child: img),
          ),
        ),
      );
    }
    final color = own ? Lc.blue200 : Tw.primary600;
    return LcFocusable(
      onActivate: _open,
      builder: (hover, focused) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(LucideIcons.paperclip, size: 12, color: color),
        const SizedBox(width: 6),
        Flexible(child: Text(_fileName(url), style: twText(12, color: color, decoration: TextDecoration.underline))),
      ]),
    );
  }
}

/// LinkifiedText + HighlightText: URLs become links (new window), the chat
/// search term is marked.
class _LinkifiedText extends StatefulWidget {
  const _LinkifiedText({required this.text, required this.query, required this.style, required this.own});

  final String text;
  final String query;
  final TextStyle style;
  final bool own;

  @override
  State<_LinkifiedText> createState() => _LinkifiedTextState();
}

class _LinkifiedTextState extends State<_LinkifiedText> {
  final _recognizers = <TapGestureRecognizer>[];

  @override
  void dispose() {
    for (final r in _recognizers) {
      r.dispose();
    }
    super.dispose();
  }

  List<InlineSpan> _highlight(String text, TextStyle? extra) {
    final q = widget.query;
    if (q.isEmpty || text.isEmpty) return [TextSpan(text: text, style: extra)];
    final dark = context.isDark;
    final mark = TextStyle(backgroundColor: dark ? const Color(0xFFA16207) : Lc.yellow200, color: dark ? Tw.white : Tw.gray900);
    final out = <InlineSpan>[];
    final re = RegExp(RegExp.escape(q), caseSensitive: false);
    var last = 0;
    for (final m in re.allMatches(text)) {
      if (m.start > last) out.add(TextSpan(text: text.substring(last, m.start), style: extra));
      out.add(TextSpan(text: text.substring(m.start, m.end), style: extra?.merge(mark) ?? mark));
      last = m.end;
    }
    if (last < text.length) out.add(TextSpan(text: text.substring(last), style: extra));
    return out;
  }

  @override
  Widget build(BuildContext context) {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
    final dark = context.isDark;
    final linkStyle = TextStyle(
      color: widget.own ? Tw.white : (dark ? Tw.primary400 : Tw.primary600),
      decoration: TextDecoration.underline,
      decorationColor: widget.own ? Tw.white : (dark ? Tw.primary400 : Tw.primary600),
    );
    final spans = <InlineSpan>[];
    final lines = widget.text.split('\n');
    for (final (li, line) in lines.indexed) {
      var lastIndex = 0;
      for (final m in _urlRe.allMatches(line)) {
        final display = m[0]!.replaceFirst(_trailingPunct, '');
        if (m.start > lastIndex) spans.addAll(_highlight(line.substring(lastIndex, m.start), null));
        final href = display.startsWith('www.') ? 'https://$display' : display;
        final r = TapGestureRecognizer()..onTap = () => AppLinks.openExternal(href);
        _recognizers.add(r);
        spans.add(TextSpan(
          children: _highlight(display, linkStyle),
          recognizer: r,
          mouseCursor: SystemMouseCursors.click,
        ));
        lastIndex = m.start + display.length;
      }
      if (lastIndex < line.length) spans.addAll(_highlight(line.substring(lastIndex), null));
      if (li < lines.length - 1) spans.add(const TextSpan(text: '\n'));
    }
    return Text.rich(TextSpan(style: widget.style, children: spans));
  }
}

/// The bubble in edit mode: Enter or blur saves, Esc cancels.
class _InlineEditor extends StatefulWidget {
  const _InlineEditor({required this.msg, required this.own, required this.onDone});

  final LcMessage msg;
  final bool own;
  final ValueChanged<String?> onDone;

  @override
  State<_InlineEditor> createState() => _InlineEditorState();
}

class _InlineEditorState extends State<_InlineEditor> {
  late final _c = TextEditingController(text: widget.msg.message ?? '');
  final _focus = FocusNode();
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _c.selection = TextSelection.collapsed(offset: _c.text.length);
    _focus.addListener(() {
      if (!_focus.hasFocus) _commit();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _done = true;
    _c.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _finish(String? value) {
    if (_done) return;
    _done = true;
    widget.onDone(value);
  }

  void _commit() {
    final trimmed = _c.text.trim();
    if (trimmed == (widget.msg.message ?? '').trim() || trimmed.isEmpty) {
      _finish(null);
      return;
    }
    _finish(trimmed);
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      constraints: const BoxConstraints(minWidth: 200),
      width: 280,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: dark ? Tw.darkCard : Tw.white,
        border: Border.all(color: Tw.primary500, width: 2),
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(16),
          topRight: const Radius.circular(16),
          bottomLeft: Radius.circular(widget.own ? 16 : 2),
          bottomRight: Radius.circular(widget.own ? 2 : 16),
        ),
        boxShadow: Tw.shadowSm,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        LcInput(
          controller: _c,
          focusNode: _focus,
          tone: LcInputTone.bare,
          minLines: 1,
          maxLines: 7,
          lineHeight: 22.75,
          textColor: dark ? Lc.darkBold : Tw.gray800,
          keyHandler: (e) {
            if (e is! KeyDownEvent) return KeyEventResult.ignored;
            if ((e.logicalKey == LogicalKeyboardKey.enter || e.logicalKey == LogicalKeyboardKey.numpadEnter) &&
                !HardwareKeyboard.instance.isShiftPressed) {
              _focus.unfocus();
              return KeyEventResult.handled;
            }
            if (e.logicalKey == LogicalKeyboardKey.escape) {
              _finish(null);
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
        ),
        const SizedBox(height: 4),
        Text('Enter or click outside to save · Esc to cancel'.tr,
            style: twText(10, lineHeight: 15, color: dark ? Lc.darkText : Lc.lightText)),
      ]),
    );
  }
}

// ── Chat search ──────────────────────────────────────────────────────────────

class _ChatSearchPanel extends StatefulWidget {
  const _ChatSearchPanel({required this.messages, required this.onHighlight, required this.onClose});

  final List<LcMessage> messages;
  final void Function(String? id, String? query) onHighlight;
  final VoidCallback onClose;

  @override
  State<_ChatSearchPanel> createState() => _ChatSearchPanelState();
}

class _ChatSearchPanelState extends State<_ChatSearchPanel> {
  final _c = TextEditingController();
  final _focus = FocusNode();
  List<String> _results = const [];
  int _current = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void didUpdateWidget(_ChatSearchPanel old) {
    super.didUpdateWidget(old);
    // useEffect([query, messages]): every refetch re-runs the search.
    if (!identical(old.messages, widget.messages)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _run();
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _run() {
    final query = _c.text;
    if (query.trim().isEmpty) {
      setState(() => _results = const []);
      widget.onHighlight(null, null);
      return;
    }
    final q = query.toLowerCase();
    final found = [
      for (final m in widget.messages)
        if (m.message != null && m.message!.toLowerCase().contains(q) && !m.deleted) m.idKey,
    ];
    setState(() {
      _results = found;
      _current = 0;
    });
    widget.onHighlight(found.firstOrNull, query);
  }

  void _nav(int dir) {
    if (_results.isEmpty) return;
    final next = (_current + dir + _results.length) % _results.length;
    setState(() => _current = next);
    widget.onHighlight(_results[next], _c.text);
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final muted = Lc.lightText;
    Widget arrow(String label, int dir, String tip) => LcFocusable(
          tooltip: tip,
          onActivate: _results.isEmpty ? null : () => _nav(dir),
          builder: (hover, focused) => Opacity(
            opacity: _results.isEmpty ? .3 : 1,
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: hover ? (dark ? Tw.darkCard : Lc.lightBg) : null,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(label, style: twText(12, color: muted)),
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: dark ? Tw.darkBg.withValues(alpha: .8) : Lc.lightBg.withValues(alpha: .8),
        border: Border(bottom: BorderSide(color: dark ? Tw.darkBorder : Lc.lightBorder)),
      ),
      child: Row(children: [
        Icon(LucideIcons.search, size: 16, color: muted),
        const SizedBox(width: 8),
        Expanded(
          child: LcInput(
            controller: _c,
            focusNode: _focus,
            tone: LcInputTone.bare,
            placeholder: 'Search in conversation…'.tr,
            hintColor: muted,
            textColor: dark ? Lc.darkBold : Tw.gray800,
            onChanged: (_) => _run(),
            keyHandler: (e) {
              if (e is! KeyDownEvent) return KeyEventResult.ignored;
              if (e.logicalKey == LogicalKeyboardKey.enter || e.logicalKey == LogicalKeyboardKey.numpadEnter) {
                _nav(HardwareKeyboard.instance.isShiftPressed ? -1 : 1);
                return KeyEventResult.handled;
              }
              if (e.logicalKey == LogicalKeyboardKey.escape) {
                widget.onClose();
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
          ),
        ),
        if (_results.isNotEmpty) ...[
          const SizedBox(width: 8),
          Text('${_current + 1}/${_results.length}', style: twText(12, color: muted)),
        ],
        const SizedBox(width: 8),
        arrow('▲', -1, 'Previous match'.tr),
        const SizedBox(width: 8),
        arrow('▼', 1, 'Next match'.tr),
        const SizedBox(width: 8),
        LcFocusable(
          tooltip: 'Close search'.tr,
          onActivate: widget.onClose,
          builder: (hover, focused) => Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: hover ? (dark ? Tw.darkCard : Lc.lightBg) : null,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Icon(LucideIcons.x, size: 16, color: muted),
          ),
        ),
      ]),
    );
  }
}

// ── AI reply panel ───────────────────────────────────────────────────────────

class _AiReplyPanel extends StatefulWidget {
  const _AiReplyPanel({required this.messages, required this.generate, required this.onUseReply, required this.onClose});

  final List<LcMessage> messages;
  final Future<String> Function(String transcript) generate;
  final ValueChanged<String> onUseReply;
  final VoidCallback onClose;

  @override
  State<_AiReplyPanel> createState() => _AiReplyPanelState();
}

class _AiReplyPanelState extends State<_AiReplyPanel> {
  String _reply = '';
  bool _loading = false;
  String? _error;
  final _edited = TextEditingController();

  @override
  void initState() {
    super.initState();
    _generate();
  }

  @override
  void dispose() {
    _edited.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    setState(() {
      _loading = true;
      _error = null;
      _reply = '';
      _edited.text = '';
    });
    try {
      final all = widget.messages;
      final recent = all.sublist(math.max(0, all.length - 30)).where((m) => (m.message ?? '').isNotEmpty && !m.deleted);
      final transcript = recent.map((m) => '${m.sender == 'user' ? 'Agent' : 'Visitor'}: ${m.message}').join('\n');
      final text = await widget.generate(transcript);
      if (!mounted) return;
      setState(() {
        _reply = text;
        _edited.text = text;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e is LcHttpError ? e.message : 'Failed to generate reply.'.tr);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final muted = Lc.lightText;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: dark ? Tw.darkBorder : Lc.lightBorder)),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: dark
              ? [Tw.primary900.withValues(alpha: .1), Tw.darkCard]
              : [Tw.primary50.withValues(alpha: .5), Tw.white],
        ),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Icon(LucideIcons.sparkles, size: 16, color: Tw.primary600),
          const SizedBox(width: 8),
          Expanded(
            child: Text('AI Suggested Reply'.tr, style: twText(14, weight: FontWeight.w600, color: dark ? Lc.darkBold : Tw.gray900)),
          ),
          LcFocusable(
            tooltip: 'Regenerate'.tr,
            onActivate: _loading ? null : _generate,
            builder: (hover, focused) => Opacity(
              opacity: _loading ? .4 : 1,
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                    color: hover ? (dark ? Tw.darkBg : Lc.lightBg) : null, borderRadius: BorderRadius.circular(8)),
                child: _loading
                    ? SpinIcon(icon: LucideIcons.refreshCw, size: 14, color: muted)
                    : Icon(LucideIcons.refreshCw, size: 14, color: muted),
              ),
            ),
          ),
          const SizedBox(width: 4),
          LcFocusable(
            tooltip: 'Close'.tr,
            onActivate: widget.onClose,
            builder: (hover, focused) => Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                  color: hover ? (dark ? Tw.darkBg : Lc.lightBg) : null, borderRadius: BorderRadius.circular(8)),
              child: Icon(LucideIcons.x, size: 14, color: muted),
            ),
          ),
        ]),
        if (_loading) ...[
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(children: [
              const LcBounceDots(size: 6, gap: 4),
              const SizedBox(width: 8),
              Text('Analysing conversation…'.tr, style: twText(12, color: muted)),
            ]),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
                color: dark ? Tw.red900.withValues(alpha: .2) : Tw.red50, borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              Icon(LucideIcons.circleAlert, size: 14, color: dark ? Tw.red400 : Tw.red600),
              const SizedBox(width: 8),
              Expanded(child: Text(_error!, style: twText(12, color: dark ? Tw.red400 : Tw.red600))),
            ]),
          ),
        ],
        if (_reply.isNotEmpty && !_loading) ...[
          const SizedBox(height: 12),
          LcInput(
            controller: _edited,
            tone: LcInputTone.white,
            radius: 12,
            minLines: 3,
            maxLines: 3,
            lineHeight: 22.75,
            placeholder: 'Edit before sending…'.tr,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            LcFocusable(
              onActivate: widget.onClose,
              builder: (hover, focused) => Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: hover ? Lc.lightBg : null,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: dark ? Tw.darkBorder : Lc.lightBorder),
                ),
                child: Text('Discard'.tr, style: twText(12, color: dark ? Lc.darkBold : Tw.gray700)),
              ),
            ),
            const SizedBox(width: 8),
            LcFocusable(
              onActivate: _edited.text.trim().isEmpty
                  ? null
                  : () {
                      widget.onUseReply(_edited.text.trim());
                      widget.onClose();
                    },
              builder: (hover, focused) => Opacity(
                opacity: _edited.text.trim().isEmpty ? .4 : 1,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: hover ? Tw.primary700 : Tw.primary600,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(LucideIcons.send, size: 12, color: Tw.white),
                    const SizedBox(width: 6),
                    Text('Use this reply'.tr, style: twText(12, weight: FontWeight.w500, color: Tw.white)),
                  ]),
                ),
              ),
            ),
          ]),
        ],
      ]),
    );
  }
}

