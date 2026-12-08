import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/hoverable.dart';
import '../../../core/widgets/ui_kit.dart';
import '../../content/blog/blog_form_widgets.dart' show BlogDateTimeField;
import '../../content/blog/blog_rich_text.dart';
import '../../projects/widgets/react_project_card.dart' show SpinIcon, Tw, twText;
import '../../shell/page_frame.dart';
import 'email_api.dart';
import 'email_pages_api.dart';
import 'email_widgets.dart';
import 'generate_email_ai_dialog.dart';

/// (EmailMarketing)/create-email-campaign/page.jsx — "Create New Campaign"
/// (no editor): mail account, list, subject, body, optional schedule, and
/// "Create Email With AI". With `?edit={id}` it loads that campaign and saves
/// it back ("Edit Campaign").
///
/// Serves `/create-email-campaign` and `/create-email-campaign?edit=:id`.
///
/// The body is the web's Quill editor; the desktop uses the app's rich-text
/// field (Markdown-style marks, blog_rich_text.dart). The web sends the body's
/// text content only (`stripHtml(body)`), so the payload is the same plain
/// text either way.
class CreateEmailCampaignScreen extends ConsumerStatefulWidget {
  const CreateEmailCampaignScreen({super.key, this.editId});

  /// The `edit` query parameter.
  final String? editId;

  @override
  ConsumerState<CreateEmailCampaignScreen> createState() => _CreateEmailCampaignScreenState();
}

class _CreateEmailCampaignScreenState extends ConsumerState<CreateEmailCampaignScreen> {
  String _deliveryType = 'free';
  String _mailAccount = '';
  String _list = '';
  final _subject = TextEditingController();
  final _body = TextEditingController();
  String _scheduleDate = '';
  bool _submitting = false;
  bool _fetchingCampaign = false;

  List<EmailRow> _mailAccounts = const [];
  List<EmailRow> _contactLists = const [];
  bool _mailAccountsLoading = false;
  bool _contactListsLoading = false;
  Timer? _leaveTimer;

  bool get _isEdit => (widget.editId ?? '').isNotEmpty;

  @override
  void initState() {
    super.initState();
    _loadMailAccounts();
    _loadContactLists();
    if (_isEdit) _prefill();
  }

  @override
  void dispose() {
    _subject.dispose();
    _body.dispose();
    _leaveTimer?.cancel();
    super.dispose();
  }

  /// Mail accounts load while the delivery type is 'free' (Personal IP).
  Future<void> _loadMailAccounts() async {
    if (_deliveryType != 'free') {
      setState(() {
        _mailAccounts = const [];
        _mailAccount = '';
      });
      return;
    }
    setState(() => _mailAccountsLoading = true);
    List<EmailRow> list = const [];
    try {
      list = await ref.read(emailApiProvider).fetchMailAccounts();
    } on ApiException {
      list = const [];
    }
    if (mounted) {
      setState(() {
        _mailAccounts = list;
        _mailAccountsLoading = false;
      });
    }
  }

  Future<void> _loadContactLists() async {
    setState(() => _contactListsLoading = true);
    List<EmailRow> list = const [];
    try {
      list = await ref.read(emailApiProvider).fetchContactLists();
    } on ApiException {
      list = const [];
    }
    if (mounted) {
      setState(() {
        _contactLists = list;
        _contactListsLoading = false;
      });
    }
  }

  Future<void> _prefill() async {
    setState(() => _fetchingCampaign = true);
    EmailRow? c;
    String? error;
    try {
      c = await ref.read(emailPagesApiProvider).fetchEmailCampaignById(widget.editId);
    } on ApiException catch (e) {
      error = e.message;
    }
    if (!mounted) return;
    setState(() => _fetchingCampaign = false);
    if (c == null) {
      showToast(context, (error ?? '').isNotEmpty ? error! : 'Could not load campaign details'.tr, error: true);
      return;
    }
    final previous = _deliveryType;
    setState(() {
      _deliveryType = jsTruthy(c!['delivery_type'])
          ? jsToString(c['delivery_type'])
          : (jsTruthy(c['mail_account_id']) ? 'free' : 'paid');
      if (jsTruthy(c['mail_account_id'])) _mailAccount = jsToString(c['mail_account_id']);
      if (jsTruthy(c['list_id'])) _list = jsToString(c['list_id']);
      _subject.text = (jsTruthy(c['subject']) ? jsToString(c['subject']) : '').replaceAll(RegExp(r'^"|"$'), '');
      _body.text = htmlToEditorText(jsTruthy(c['body']) ? jsToString(c['body']) : '');
      final raw = _or(c['datetime'], c['schedule_datetime']);
      if (raw != null) {
        final s = jsToString(raw).replaceFirst(' ', 'T');
        _scheduleDate = s.length > 16 ? s.substring(0, 16) : s;
      }
    });
    if (_deliveryType != previous) {
      final keep = _mailAccount;
      await _loadMailAccounts();
      if (mounted && _deliveryType == 'free') setState(() => _mailAccount = keep);
    }
  }

  static Object? _or(Object? a, Object? b) => jsTruthy(a) ? a : (jsTruthy(b) ? b : null);

  Future<void> _useAiResult() async {
    final r = await showGenerateEmailAiDialog(context);
    if (r == null || !mounted) return;
    setState(() {
      if (r.subject.isNotEmpty) _subject.text = r.subject;
      if (r.body.isNotEmpty) _body.text = htmlToEditorText(r.body);
    });
  }

  void _leave() => ref.read(emailLinkProvider)(context, '/email-campaigns');

  Future<void> _submit() async {
    if (_submitting) return;
    if (_list.isEmpty) return showToast(context, 'Please select a contact list.'.tr, error: true);
    if (_subject.text.trim().isEmpty) return showToast(context, 'Please enter an email subject.'.tr, error: true);
    if (_body.text.trim().isEmpty) return showToast(context, 'Please write the email body.'.tr, error: true);
    if (_deliveryType == 'free' && _mailAccount.isEmpty) {
      return showToast(context, 'Please select a mail account for free IP delivery.'.tr, error: true);
    }
    setState(() => _submitting = true);
    final payload = CampaignPayload(
      deliveryType: _deliveryType,
      mailAccountId: _deliveryType == 'free' ? _mailAccount : null,
      listId: _list,
      subject: _subject.text,
      body: editorTextToPlain(_body.text),
      scheduleDatetime: _scheduleDate,
    );
    final api = ref.read(emailPagesApiProvider);
    try {
      final message =
          _isEdit ? await api.updateEmailCampaign(widget.editId, payload) : await api.createEmailCampaignScratch(payload);
      if (!mounted) return;
      showToast(context, message);
      if (!_isEdit) {
        setState(() {
          _list = '';
          _mailAccount = '';
          _subject.clear();
          _body.clear();
          _scheduleDate = '';
        });
      } else {
        // The web pushes /marketing/campaigns, a route it doesn't have; the
        // campaigns list is where it means to go.
        _leaveTimer = Timer(const Duration(milliseconds: 1200), () {
          if (mounted) _leave();
        });
      }
    } on ApiException catch (e) {
      if (mounted) {
        showToast(
            context,
            e.message.isNotEmpty
                ? e.message
                : (_isEdit
                    ? 'Failed to update campaign. Please try again.'.tr
                    : 'Failed to create campaign. Please try again.'.tr),
            error: true);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    if (_fetchingCampaign) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SpinIcon(size: 32, color: Tw.primary500),
          const SizedBox(height: 12),
          Text('Loading campaign details…'.tr, style: twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
        ]),
      );
    }
    return PageFrame(children: [
      Breadcrumb(items: [Crumb('Create Email Campaign'.tr)]),
      Padding(
        padding: const EdgeInsets.only(bottom: 32),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_isEdit ? 'Edit Campaign'.tr : 'Create New Campaign'.tr,
                  style: twText(30, lineHeight: 36, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
              const SizedBox(height: 4),
              Text(
                  _isEdit
                      ? 'Update the details of your existing campaign'.tr
                      : 'Design and Launch Your Next Successful Marketing Campaign'.tr,
                  style: twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
            ]),
          ),
          const SizedBox(width: 12),
          Hoverable(
            onTap: _useAiResult,
            builder: (hover) => AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              decoration: BoxDecoration(
                color: hover ? Tw.primary700 : Tw.primary600,
                borderRadius: BorderRadius.circular(999),
                boxShadow: hover ? Tw.shadowLg : null,
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(LucideIcons.sparkles, size: 16, color: Tw.white),
                const SizedBox(width: 8),
                Text(_isEdit ? 'Regenerate With AI'.tr : 'Create Email With AI'.tr,
                    style: twText(14, weight: FontWeight.w600, color: Tw.white)),
              ]),
            ),
          ),
        ]),
      ),
      Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: dark ? Tw.gray900 : Tw.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: dark ? Tw.gray700 : Tw.gray200),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (_deliveryType == 'free') ...[
            _label('Mail Account'.tr),
            _select(
              value: _mailAccount,
              loading: _mailAccountsLoading,
              placeholder: _mailAccountsLoading ? 'Loading accounts…'.tr : 'Select Mail Account'.tr,
              options: [
                for (final a in _mailAccounts)
                  EmailOption(
                    jsToString(a['id']),
                    jsText(_or(_or(a['senderemail'], a['username']), a['host']) ?? 'Account #{id}'.trf({'id': jsText(a['id'])})),
                  ),
              ],
              onChanged: (v) => setState(() => _mailAccount = v),
            ),
            if (!_mailAccountsLoading && _mailAccounts.isEmpty) _note('No mail accounts found. Please add one first.'.tr),
            const SizedBox(height: 20),
          ],
          _label('List'.tr),
          _select(
            value: _list,
            loading: _contactListsLoading,
            placeholder: _contactListsLoading ? 'Loading lists…'.tr : 'Select List'.tr,
            options: [
              for (final l in _contactLists)
                EmailOption(jsToString(l['id']), jsTruthy(l['name']) ? jsText(l['name']) : 'List #{id}'.trf({'id': jsText(l['id'])})),
            ],
            onChanged: (v) => setState(() => _list = v),
          ),
          if (!_contactListsLoading && _contactLists.isEmpty) _note('No lists found. Please create a contact list first.'.tr),
          const SizedBox(height: 20),
          _label('Subject'.tr),
          EmailInput(
            controller: _subject,
            placeholder: 'Enter email subject...'.tr,
            radius: 12,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            lightBorder: Tw.gray200,
            darkBorder: Tw.gray700,
            darkBg: Tw.gray800,
          ),
          const SizedBox(height: 20),
          _label('Body'.tr),
          BlogRichTextEditor(controller: _body, placeholder: 'Write your email body here...'.tr, minHeight: 380),
          const SizedBox(height: 20),
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: '${'Schedule DateTime'.tr} '),
                TextSpan(
                    text: '(Optional)'.tr,
                    style: TextStyle(fontWeight: FontWeight.w400, color: dark ? Tw.gray500 : Tw.gray400)),
              ]),
              style: twText(14, weight: FontWeight.w600, color: dark ? Tw.gray300 : Tw.gray700),
            ),
          ),
          BlogDateTimeField(value: _scheduleDate, onChanged: (v) => setState(() => _scheduleDate = v)),
          const SizedBox(height: 28),
          Row(children: [
            Opacity(
              opacity: _submitting ? .6 : 1,
              child: Hoverable(
                onTap: _submitting ? null : _submit,
                builder: (hover) => AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: hover && !_submitting ? Tw.primary700 : Tw.primary600,
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: hover && !_submitting ? Tw.shadowLg : null,
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (_submitting) ...[const SpinIcon(size: 16, color: Tw.white), const SizedBox(width: 8)],
                    Text(
                        _submitting
                            ? (_isEdit ? 'Saving…'.tr : 'Creating…'.tr)
                            : (_isEdit ? 'Save Changes'.tr : 'Create Campaign'.tr),
                        style: twText(14, weight: FontWeight.w600, color: Tw.white)),
                  ]),
                ),
              ),
            ),
            if (_isEdit) ...[
              const SizedBox(width: 12),
              Hoverable(
                onTap: _leave,
                builder: (hover) => AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: hover ? (dark ? Tw.gray700 : Tw.gray200) : (dark ? Tw.gray800 : Tw.gray100),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text('Cancel'.tr, style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray600)),
                ),
              ),
            ],
          ]),
        ]),
      ),
      const SizedBox(height: 24),
    ]);
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text,
            style: twText(14, weight: FontWeight.w600, color: context.isDark ? Tw.gray300 : Tw.gray700)),
      );

  Widget _note(String text) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(text, style: twText(12, color: context.isDark ? Tw.amber400 : Tw.amber600)),
      );

  Widget _select({
    required String value,
    required bool loading,
    required String placeholder,
    required List<EmailOption> options,
    required ValueChanged<String> onChanged,
  }) =>
      Stack(alignment: Alignment.centerRight, children: [
        EmailSelect(
          value: value,
          enabled: !loading,
          radius: 12,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          lightBorder: Tw.gray200,
          darkBorder: Tw.gray700,
          darkBg: Tw.gray800,
          options: [EmailOption('', placeholder), ...options],
          onChanged: onChanged,
        ),
        if (loading)
          Positioned(
            right: 12,
            child: IgnorePointer(
              child: ColoredBox(
                color: context.isDark ? Tw.gray800 : Tw.white,
                child: const SpinIcon(size: 16, color: Tw.gray400),
              ),
            ),
          ),
      ]);
}
