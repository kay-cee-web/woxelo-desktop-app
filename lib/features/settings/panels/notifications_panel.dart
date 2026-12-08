import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/hoverable.dart';
import '../../auth/auth_controller.dart';
import '../../projects/widgets/react_project_card.dart' show SpinIcon, Tw, twText;
import '../../shell/data/shell_data.dart';
import '../profile/notification_settings_api.dart';
import '../settings_shared.dart';

/// (components)/settings/NotificationsPanel.jsx: Settings → Notifications.
/// What the active workspace gets told about, and where: in-app (the bell),
/// email, and chat (its Autopilot on WhatsApp or Telegram).
///
/// Every switch saves on its own: the UI moves first, only the changed value
/// is PUT, and the full settings the server answers with replace local state.
/// A refusal puts the previous state back and toasts the backend's message.
class NotificationsPanel extends ConsumerStatefulWidget {
  const NotificationsPanel({super.key});

  @override
  ConsumerState<NotificationsPanel> createState() => _NotificationsPanelState();
}

/// CHANNELS.
const _channels = [
  ('in_app', /*tr*/ 'In-app', /*tr*/ 'The bell at the top of the dashboard.', LucideIcons.bell),
  ('email', /*tr*/ 'Email', /*tr*/ 'Sent to the address below.', LucideIcons.mail),
  ('chat', /*tr*/ 'Chat', /*tr*/ 'Your Autopilot on WhatsApp or Telegram.', LucideIcons.messageCircle),
];

class _NotificationsPanelState extends ConsumerState<NotificationsPanel> {
  final _emailDraft = TextEditingController();
  final _emailFocus = FocusNode();

  int? _workspaceId;
  NotificationSettings? _settings;
  bool _loading = true;
  String _loadError = '';
  bool _savingEmail = false;

  /// Guards against a slow answer for a workspace the user has left.
  int _loadSeq = 0;

  @override
  void initState() {
    super.initState();
    ref.listenManual(workspacesProvider.select((s) => s.value?.active?.id), (_, id) {
      _workspaceId = id;
      _load();
    }, fireImmediately: true);
    _emailFocus.addListener(() {
      if (!_emailFocus.hasFocus) _saveEmail();
    });
  }

  @override
  void dispose() {
    _emailDraft.dispose();
    _emailFocus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final workspaceId = _workspaceId;
    if (workspaceId == null) return;
    final seq = ++_loadSeq;
    void set(VoidCallback fn) {
      if (mounted && seq == _loadSeq) setState(fn);
    }

    set(() {
      _loading = true;
      _loadError = '';
    });
    try {
      final next = await ref.read(notificationSettingsApiProvider).fetch(workspaceId);
      set(() {
        _settings = next;
        _emailDraft.text = '${next?['email_to'] ?? ''}';
      });
    } catch (error) {
      set(() => _loadError = notificationErrorText(error, 'Could not load your notification settings.'.tr));
    } finally {
      set(() => _loading = false);
    }
  }

  /// Optimistic save of one changed value; returns whether the server took it.
  Future<bool> _save(Map<String, dynamic> change) async {
    final previous = _settings;
    final workspaceId = _workspaceId;
    if (previous == null || workspaceId == null) return false;
    setState(() => _settings = applyNotificationChange(previous, change));
    try {
      final next = await ref.read(notificationSettingsApiProvider).update(workspaceId, change);
      if (mounted && next != null) setState(() => _settings = next);
      return true;
    } catch (error) {
      if (mounted) {
        setState(() => _settings = previous);
        showToast(context, notificationErrorText(error, 'Could not save that change.'.tr), error: true);
      }
      return false;
    }
  }

  Future<void> _saveEmail() async {
    if (_savingEmail || _settings == null) return;
    final value = _emailDraft.text.trim();
    if (value == '${_settings?['email_to'] ?? ''}') return;
    setState(() => _savingEmail = true);
    final ok = await _save({'email_to': value.isEmpty ? null : value});
    if (!mounted) return;
    setState(() => _savingEmail = false);
    if (ok) {
      showToast(context, value.isNotEmpty
              ? 'Emails will go to {email}'.trf({'email': value})
              : 'Emails will go to your account email'.tr);
    } else {
      _emailDraft.text = '${_settings?['email_to'] ?? ''}';
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final workspace = ref.watch(workspacesProvider).value?.active;

    if (_workspaceId == null || _loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 96),
        child: Center(child: SpinIcon(size: 28, color: Tw.primary600)),
      );
    }

    final settings = _settings;
    if (_loadError.isNotEmpty || settings == null) {
      return SectionCard(
        title: 'Notifications'.tr,
        icon: LucideIcons.bell,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_loadError.isNotEmpty ? _loadError : 'No settings came back.'.tr,
              style: twText(14, color: dark ? Tw.red400 : Tw.red600)),
          const SizedBox(height: 12),
          Hoverable(
            onTap: _load,
            builder: (hover) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: hover ? (dark ? Tw.gray700 : Tw.gray50) : null,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: dark ? Tw.gray600 : Tw.gray200),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(LucideIcons.refreshCw, size: 14, color: dark ? Tw.gray300 : Tw.gray700),
                const SizedBox(width: 6),
                Text('Try again'.tr, style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray700)),
              ]),
            ),
          ),
        ]),
      );
    }

    final channels = settings['channels'] is Map ? settings['channels'] as Map : const {};
    final rawEvents = settings['events'] is Map ? settings['events'] as Map : const {};
    final events = [
      for (final e in rawEvents.entries) ('${e.key}', e.value is Map ? e.value as Map : const {}),
    ];
    final groups = [
      for (final (id, label) in notificationEventGroups)
        (label, events.where((e) => notificationEventGroup(e.$1) == id).toList()),
    ].where((g) => g.$2.isNotEmpty).toList();

    final muted = dark ? Tw.gray400 : Tw.gray500;
    final border = dark ? Tw.gray700 : Tw.gray100;

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // ── Channels ──
      SectionCard(
        title: 'Channels'.tr,
        icon: LucideIcons.bell,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(
            workspace?.name != null
                ? 'Where {workspace} tells you what happened. Turning a channel off stops it for every event below.'
                    .trf({'workspace': workspace!.name})
                : 'Where this workspace tells you what happened. Turning a channel off stops it for every event below.'
                    .tr,
            style: twText(14, color: muted),
          ),
          const SizedBox(height: 16),
          Container(
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: border)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (i, (key, label, description, icon)) in _channels.indexed)
                Container(
                  decoration: i == 0 ? null : BoxDecoration(border: Border(top: BorderSide(color: border))),
                  child: _channelRow(key, label.tr, description.tr, icon, _jsTruthy(channels[key])),
                ),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 20),

      // ── Events ──
      SectionCard(
        title: 'Events'.tr,
        icon: LucideIcons.listChecks,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(
            'Pick how you hear about each event. Only unanswered live chats are emailed until you turn '
            'more on.'.tr,
            style: twText(14, color: muted),
          ),
          const SizedBox(height: 16),
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: border)),
            child: LayoutBuilder(builder: (context, constraints) {
              final table = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: dark ? Tw.gray900.withValues(alpha: .4) : Tw.gray50,
                    border: Border(bottom: BorderSide(color: border)),
                  ),
                  child: Row(children: [
                    Expanded(child: Text('Event'.tr, style: twText(12, weight: FontWeight.w600, color: muted))),
                    for (final (key, label, _, _) in _channels)
                      SizedBox(
                        width: 76,
                        child: Column(children: [
                          Text(label.tr,
                              textAlign: TextAlign.center,
                              style: twText(12, weight: FontWeight.w600, color: muted, lineHeight: 15)),
                          if (!_jsTruthy(channels[key]))
                            Text('Off'.tr, style: twText(10, weight: FontWeight.w600, color: Tw.red500, lineHeight: 13)),
                        ]),
                      ),
                  ]),
                ),
                for (final (label, groupEvents) in groups) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
                    child: Text(label.tr.toUpperCase(),
                        style: twText(11, weight: FontWeight.w700, color: dark ? Tw.gray500 : Tw.gray400, lineHeight: 16)
                            .copyWith(letterSpacing: .55)),
                  ),
                  for (final (key, event) in groupEvents) _eventRow(key, event, channels),
                ],
              ]);
              // overflow-x-auto + min-w-[520px].
              if (constraints.maxWidth >= 520) return table;
              return SingleChildScrollView(scrollDirection: Axis.horizontal, child: SizedBox(width: 520, child: table));
            }),
          ),
        ]),
      ),
    ]);
  }

  Widget _channelRow(String key, String label, String description, IconData icon, bool on) {
    final dark = context.isDark;
    final narrow = MediaQuery.sizeOf(context).width < 640;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              color: on
                  ? (dark ? Tw.primary900.withValues(alpha: .3) : Tw.primary50)
                  : (dark ? Tw.gray700 : Tw.gray100),
            ),
            child: Icon(icon,
                size: 18, color: on ? (dark ? Tw.primary400 : Tw.primary600) : (dark ? Tw.gray400 : Tw.gray500)),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
              Text(description, style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
            ]),
          ),
          const SizedBox(width: 16),
          NotificationSwitch(
            checked: on,
            label: '{channel} notifications'.trf({'channel': label}),
            onChanged: (value) => _save({
              'channels': {key: value},
            }),
          ),
        ]),
      ),
      if (key == 'email' && on)
        Padding(
          padding: EdgeInsets.fromLTRB(narrow ? 16 : 72, 0, 16, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Send emails to'.tr,
                style: twText(12, weight: FontWeight.w600, color: dark ? Tw.gray300 : Tw.gray700)),
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 448),
              child: Opacity(
                opacity: _savingEmail ? .6 : 1,
                child: TextField(
                  controller: _emailDraft,
                  focusNode: _emailFocus,
                  enabled: !_savingEmail,
                  keyboardType: TextInputType.emailAddress,
                  // Enter blurs, and the blur saves.
                  onSubmitted: (_) => _emailFocus.unfocus(),
                  style: twText(14, color: dark ? Tw.white : Tw.gray900),
                  decoration: settingsInputDecoration(
                    context,
                    hint: _accountEmail ?? 'you@example.com',
                    suffix: _savingEmail ? const SpinIcon(size: 14, color: Tw.gray400) : null,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(LucideIcons.info, size: 13, color: dark ? Tw.gray400 : Tw.gray500),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  "Leave empty to use your account email. Live chat alerts go to that widget's own email first.".tr,
                  style: twText(12, color: dark ? Tw.gray400 : Tw.gray500),
                ),
              ),
            ]),
          ]),
        ),
    ]);
  }

  /// useAuth().user.email, for the placeholder. Watched, since the panel
  /// re-renders when the user record changes.
  String? get _accountEmail {
    final email = ref.watch(authControllerProvider).value?.email;
    return email == null || email.isEmpty ? null : email;
  }

  Widget _eventRow(String key, Map event, Map channels) {
    final dark = context.isDark;
    final label = _jsTruthy(event['label']) ? '${event['label']}' : key;
    return Hoverable(
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        color: hover ? (dark ? Tw.gray700.withValues(alpha: .4) : Tw.gray50) : Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(children: [
          Expanded(
            child: Row(children: [
              Icon(notificationEventIcon(key), size: 15, color: Tw.gray400),
              const SizedBox(width: 10),
              Expanded(
                child: Tooltip(
                  message: '${event['label'] ?? ''}',
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: twText(14, color: dark ? Tw.gray300 : Tw.gray700)),
                ),
              ),
            ]),
          ),
          for (final (channel, channelLabel, _, _) in _channels)
            SizedBox(
              width: 76,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 150),
                opacity: _jsTruthy(channels[channel]) ? 1 : .4,
                child: Center(
                  child: NotificationSwitch(
                    small: true,
                    checked: _jsTruthy(event[channel]),
                    disabled: !_jsTruthy(channels[channel]),
                    label: '{channel}: {event}'.trf({'channel': channelLabel.tr, 'event': label}),
                    onChanged: (value) => _save({
                      'events': {
                        key: {channel: value},
                      },
                    }),
                  ),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

/// `!!value`.
bool _jsTruthy(Object? v) => v != null && v != false && v != 0 && v != '';

/// Switch: the panel's pill toggle, 44×24 (36×20 when [small]).
class NotificationSwitch extends StatelessWidget {
  const NotificationSwitch({
    super.key,
    required this.checked,
    required this.onChanged,
    required this.label,
    this.disabled = false,
    this.small = false,
  });

  final bool checked;
  final ValueChanged<bool> onChanged;
  final String label;
  final bool disabled;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final w = small ? 36.0 : 44.0;
    final h = small ? 20.0 : 24.0;
    final thumb = small ? 16.0 : 20.0;
    return Semantics(
      toggled: checked,
      enabled: !disabled,
      label: label,
      child: Opacity(
        opacity: disabled ? .4 : 1,
        child: Hoverable(
          onTap: disabled ? null : () => onChanged(!checked),
          builder: (_) => AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: w,
            height: h,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              color: checked ? Tw.primary600 : (dark ? Tw.gray600 : Tw.gray200),
            ),
            child: AnimatedAlign(
              duration: const Duration(milliseconds: 200),
              alignment: checked ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                width: thumb,
                height: thumb,
                decoration: const BoxDecoration(shape: BoxShape.circle, color: Tw.white, boxShadow: Tw.shadow),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
