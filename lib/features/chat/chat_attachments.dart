import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/hoverable.dart';
import '../gallery/gallery_api.dart' show UploadSource, galleryApiProvider, galleryUploadUrl, imageExtensions;
import '../projects/widgets/react_project_card.dart' show SpinIcon, Tw, twText;

// ── chat/useChatAttachments.js ───────────────────────────────────────────────

/// The picker's accept list: ImageGallery's `image/*`.
const attachmentAccept = 'image/*';

/// The same extensions as a file-dialog filter.
final attachmentExtensions = imageExtensions;

/// The server-side cap in ImageGallery is 5MB; rejected early with a clear
/// message.
const maxAttachmentBytes = 5 * 1024 * 1024;

enum AttachmentStatus { uploading, done, error }

/// One chip: client state only, never sent anywhere.
class ChatAttachment {
  const ChatAttachment({
    required this.id,
    required this.name,
    required this.size,
    this.url = '',
    this.status = AttachmentStatus.uploading,
    this.progress = 0,
    this.error = '',
  });

  final String id;
  final String name;
  final int size;
  final String url;
  final AttachmentStatus status;
  final int progress;
  final String error;

  ChatAttachment copyWith({String? url, AttachmentStatus? status, int? progress, String? error}) => ChatAttachment(
        id: id,
        name: name,
        size: size,
        url: url ?? this.url,
        status: status ?? this.status,
        progress: progress ?? this.progress,
        error: error ?? this.error,
      );
}

/// Opens the file dialog; an empty list when cancelled.
typedef AttachmentPicker = Future<List<UploadSource>> Function();

/// Uploads one file and returns its stored URL. Throws [ApiException].
typedef AttachmentUploader = Future<String> Function(UploadSource file, void Function(int percent) onProgress);

final chatAttachmentPickerProvider = Provider<AttachmentPicker>((ref) => () async {
      final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: attachmentExtensions);
      return [
        for (final f in files)
          if (f.path != null) UploadSource.path(f.path!, f.name, size: await f.length()),
      ];
    });

/// The image library's own upload (`POST /gallery`, field `file`,
/// `type: image`) — the same call the web hook goes through.
final chatAttachmentUploaderProvider = Provider<AttachmentUploader>((ref) {
  final api = ref.watch(galleryApiProvider);
  return (file, onProgress) async {
    final data = await api.upload(file, type: 'image', onProgress: onProgress);
    final url = galleryUploadUrl(data);
    if (url.isEmpty) throw ApiException('The upload succeeded but no image URL came back.'.tr);
    return url;
  };
});

var _attachmentSeq = 0;

int _sizeOf(UploadSource f) {
  if (f.size != null) return f.size!;
  if (f.bytes != null) return f.bytes!.length;
  try {
    return File(f.path!).lengthSync();
  } catch (_) {
    return 0;
  }
}

/// useChatAttachments: take image files, push each to the shared gallery, and
/// keep a chip per file so the upload can be watched and removed.
///
/// Problems (size, count, a failed upload) go to [onNotify] — the web's
/// `onNotify`, surfaced as a toast or the composer's error slot.
class ChatAttachmentsController extends ChangeNotifier {
  ChatAttachmentsController({required this.upload, this.pick, this.onNotify, this.maxFiles = 5});

  /// Wired to the app's file dialog and gallery upload.
  factory ChatAttachmentsController.fromRef(WidgetRef ref, {ValueChanged<String>? onNotify, int maxFiles = 5}) =>
      ChatAttachmentsController(
        upload: ref.read(chatAttachmentUploaderProvider),
        pick: ref.read(chatAttachmentPickerProvider),
        onNotify: onNotify,
        maxFiles: maxFiles,
      );

  final AttachmentUploader upload;
  final AttachmentPicker? pick;
  ValueChanged<String>? onNotify;
  final int maxFiles;

  var _attachments = <ChatAttachment>[];
  bool _disposed = false;

  List<ChatAttachment> get attachments => List.unmodifiable(_attachments);

  /// True while at least one upload is still in flight.
  bool get isUploading => _attachments.any((a) => a.status == AttachmentStatus.uploading);

  /// Only the ones that finished — what a payload would actually carry.
  List<String> get uploadedUrls =>
      [for (final a in _attachments) if (a.status == AttachmentStatus.done) a.url];

  void _commit(List<ChatAttachment> next) {
    if (_disposed) return;
    _attachments = next;
    notifyListeners();
  }

  void _patch(String id, ChatAttachment Function(ChatAttachment) patch) =>
      _commit([for (final a in _attachments) a.id == id ? patch(a) : a]);

  void _notify(String message) {
    if (!_disposed) onNotify?.call(message);
  }

  /// The "+" button: open the picker and add what comes back.
  Future<void> openFilePicker() async {
    final picker = pick;
    if (picker == null) return;
    final files = await picker();
    await addFiles(files);
  }

  /// handleFilesSelected: cap, size-check, then upload each file.
  Future<void> addFiles(List<UploadSource> picked) async {
    if (picked.isEmpty) return;
    final room = (maxFiles - _attachments.length).clamp(0, maxFiles);
    if (room == 0) {
      _notify('You can attach up to {max} files at a time.'.trf({'max': maxFiles}));
      return;
    }
    if (picked.length > room) {
      _notify('Only the first {count} file(s) were added — the limit is {max}.'.trf({'count': room, 'max': maxFiles}));
    }

    final accepted = <(ChatAttachment, UploadSource)>[];
    for (final file in picked.take(room)) {
      final size = _sizeOf(file);
      if (size > maxAttachmentBytes) {
        _notify('"{name}" is larger than 5MB and was skipped.'.trf({'name': file.name}));
        continue;
      }
      _attachmentSeq += 1;
      accepted.add((
        ChatAttachment(id: 'attachment-${DateTime.now().millisecondsSinceEpoch}-$_attachmentSeq', name: file.name, size: size),
        file,
      ));
    }
    if (accepted.isEmpty) return;

    _commit([..._attachments, for (final (chip, _) in accepted) chip]);
    await Future.wait([for (final (chip, file) in accepted) _uploadOne(chip, file)]);
  }

  Future<void> _uploadOne(ChatAttachment entry, UploadSource file) async {
    try {
      final url = await upload(file, (percent) => _patch(entry.id, (a) => a.copyWith(progress: percent)));
      if (url.isEmpty) throw ApiException('The upload succeeded but no image URL came back.'.tr);
      _patch(entry.id, (a) => a.copyWith(status: AttachmentStatus.done, progress: 100, url: url));
    } catch (e) {
      final message = e is ApiException ? e.message : (e.toString().isEmpty ? 'Upload failed'.tr : e.toString());
      _patch(entry.id, (a) => a.copyWith(status: AttachmentStatus.error, error: message));
      _notify('Couldn\'t upload "{name}": {error}'.trf({'name': file.name, 'error': message}));
    }
  }

  void remove(String id) => _commit([for (final a in _attachments) if (a.id != id) a]);

  void clear() => _commit(const []);

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

// ── chat/messageAttachments.js ───────────────────────────────────────────────

/// withAttachmentNote: [text] with the "Attached image(s):" note the backend
/// stores; untouched when there is nothing attached.
String withAttachmentNote(String text, List<String> urls) {
  if (urls.isEmpty) return text;
  final label = 'Attached image${urls.length > 1 ? 's' : ''}';
  return '$text\n\n$label:\n${urls.join('\n')}';
}

final _notePattern = RegExp(r'\n\s*Attached images?:\s*\n((?:\s*https?:\/\/\S+\s*)+)$', caseSensitive: false);

/// splitAttachmentNote: the message without its trailing note, and the URLs
/// the note carried (empty when there was none). Anchored to the end, so a URL
/// in the middle stays the user's own text.
({String text, List<String> images}) splitAttachmentNote(String? content) {
  final value = content ?? '';
  final match = _notePattern.firstMatch(value);
  if (match == null) return (text: value, images: const []);
  return (
    text: value.substring(0, match.start).trimRight(),
    images: match.group(1)!.split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList(),
  );
}

// ── Colours the chips use (Tailwind zinc / red) ─────────────────────────────

const _zinc100 = Color(0xFFF4F4F5);
const _zinc200 = Color(0xFFE4E4E7);
const _zinc300 = Color(0xFFD4D4D8);
const _zinc600 = Color(0xFF52525B);
const _zinc700 = Color(0xFF3F3F46);
const _zinc800 = Color(0xFF27272A);

Widget _networkImage(String url, {BoxFit fit = BoxFit.cover, double? width, double? height}) => Image.network(
      url,
      fit: fit,
      width: width,
      height: height,
      errorBuilder: (_, _, _) => SizedBox(
        width: width,
        height: height,
        child: const Center(child: Icon(LucideIcons.image, size: 14, color: Tw.gray400)),
      ),
    );

// ── chat/ChatAttachmentChips.jsx ─────────────────────────────────────────────

/// The row of files above a composer's text field. Presentation only — pair
/// with [ChatAttachmentsController]. [onPreview] makes a finished thumbnail
/// clickable (normally [showImageLightbox]).
class ChatAttachmentChips extends StatelessWidget {
  const ChatAttachmentChips({
    super.key,
    required this.attachments,
    required this.onRemove,
    this.onPreview,
    this.padding = const EdgeInsets.fromLTRB(16, 12, 16, 0),
  });

  final List<ChatAttachment> attachments;
  final ValueChanged<String> onRemove;
  final ValueChanged<String>? onPreview;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    if (attachments.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: padding,
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [for (final item in attachments) _Chip(item: item, onRemove: onRemove, onPreview: onPreview)],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.item, required this.onRemove, this.onPreview});

  final ChatAttachment item;
  final ValueChanged<String> onRemove;
  final ValueChanged<String>? onPreview;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final uploading = item.status == AttachmentStatus.uploading;
    final error = item.status == AttachmentStatus.error;
    final canPreview = onPreview != null && item.url.isNotEmpty && !uploading && !error;

    final box = Container(
      width: 28,
      height: 28,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: dark ? _zinc700 : Tw.gray100, borderRadius: BorderRadius.circular(6)),
      alignment: Alignment.center,
      child: uploading
          ? SpinIcon(size: 14, color: dark ? _zinc300 : Tw.gray500)
          : error
              ? const Icon(LucideIcons.circleAlert, size: 14, color: Tw.red500)
              : item.url.isNotEmpty
                  ? _networkImage(item.url, width: 28, height: 28)
                  : const Icon(LucideIcons.image, size: 14, color: Tw.gray400),
    );
    Widget thumb = box;
    if (canPreview) {
      thumb = Hoverable(
        onTap: () => onPreview!(item.url),
        tooltip: 'View image'.tr,
        builder: (hover) => AnimatedOpacity(opacity: hover ? .8 : 1, duration: const Duration(milliseconds: 150), child: box),
      );
    }

    return Tooltip(
      message: error ? item.error : item.name,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 190),
        padding: const EdgeInsets.fromLTRB(6, 6, 4, 6),
        decoration: BoxDecoration(
          color: error ? (dark ? Tw.red900.withValues(alpha: .2) : Tw.red50) : (dark ? _zinc800 : Colors.white),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: error ? (dark ? Tw.red800 : Tw.red300) : (dark ? _zinc700 : Tw.gray200)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            thumb,
            const SizedBox(width: 8),
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: twText(12,
                        weight: FontWeight.w500,
                        color: error ? (dark ? Tw.red300 : Tw.red700) : (dark ? _zinc200 : Tw.gray700)),
                  ),
                  if (uploading)
                    Container(
                      margin: const EdgeInsets.only(top: 4),
                      height: 4,
                      width: 120,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(color: dark ? _zinc600 : Tw.gray200, borderRadius: BorderRadius.circular(999)),
                      alignment: Alignment.centerLeft,
                      child: AnimatedFractionallySizedBox(
                        duration: const Duration(milliseconds: 200),
                        widthFactor: (item.progress.clamp(0, 100)) / 100,
                        heightFactor: 1,
                        child: Container(
                          decoration: BoxDecoration(color: Tw.primary500, borderRadius: BorderRadius.circular(999)),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Hoverable(
              onTap: () => onRemove(item.id),
              tooltip: 'Remove'.tr,
              builder: (hover) => AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: hover ? (dark ? _zinc700 : Tw.gray100) : null,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Icon(LucideIcons.x,
                    size: 12, color: hover ? (dark ? _zinc100 : Tw.gray700) : Tw.gray400, semanticLabel: 'Remove {name}'.trf({'name': item.name})),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── chat/MessageAttachments.jsx ──────────────────────────────────────────────

/// The images a message was sent with, as 80px thumbnails above the bubble.
/// [onPreview] makes them clickable; [alignEnd] for user messages.
class MessageAttachments extends StatelessWidget {
  const MessageAttachments({super.key, required this.images, this.onPreview, this.alignEnd = true});

  final List<String> images;
  final ValueChanged<String>? onPreview;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    if (images.isEmpty) return const SizedBox.shrink();
    final dark = context.isDark;
    Widget thumb(String src) => Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: dark ? _zinc700 : Tw.gray200),
          ),
          child: _networkImage(src, width: 80, height: 80),
        );
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        alignment: alignEnd ? WrapAlignment.end : WrapAlignment.start,
        children: [
          for (final src in images)
            onPreview == null
                ? thumb(src)
                : Hoverable(
                    onTap: () => onPreview!(src),
                    tooltip: 'View image'.tr,
                    builder: (hover) => AnimatedOpacity(
                      opacity: hover ? .8 : 1,
                      duration: const Duration(milliseconds: 150),
                      child: thumb(src),
                    ),
                  ),
        ],
      ),
    );
  }
}

// ── (components)/ImageLightbox.jsx ───────────────────────────────────────────

/// One image, full-size, over a dimmed and blurred page. Closes on the
/// backdrop, the X, or Escape.
Future<void> showImageLightbox(BuildContext context, String url, {String alt = /*tr*/ 'Attachment'}) {
  if (url.isEmpty) return Future.value();
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.transparent,
    barrierLabel: alt.tr,
    transitionDuration: const Duration(milliseconds: 120),
    pageBuilder: (context, _, _) => SafeArea(child: ImageLightbox(src: url, alt: alt, onClose: () => Navigator.of(context).maybePop())),
    transitionBuilder: (context, animation, _, child) => FadeTransition(opacity: animation, child: child),
  );
}

class ImageLightbox extends StatelessWidget {
  const ImageLightbox({super.key, required this.src, required this.onClose, this.alt = /*tr*/ 'Attachment'});

  final String src;
  final String alt;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final large = screen.width >= 640;
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): onClose},
      child: Focus(
        autofocus: true,
        child: Semantics(
          label: alt.tr,
          scopesRoute: true,
          explicitChildNodes: true,
          child: Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  onTap: onClose,
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                    child: ColoredBox(color: Colors.black.withValues(alpha: .85)),
                  ),
                ),
              ),
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: 1024, maxHeight: screen.height * .85 + 48),
                    child: GestureDetector(
                      onTap: () {},
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Hoverable(
                            onTap: onClose,
                            tooltip: 'Close'.tr,
                            builder: (hover) => AnimatedContainer(
                              duration: const Duration(milliseconds: 150),
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: hover ? Colors.white.withValues(alpha: .1) : null,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(LucideIcons.x,
                                  size: large ? 32 : 24, color: hover ? Tw.gray300 : Colors.white, semanticLabel: 'Close'.tr),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Flexible(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Image.network(
                                src,
                                fit: BoxFit.contain,
                                semanticLabel: alt.tr,
                                errorBuilder: (_, _, _) => Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Text(alt.tr, style: twText(14, color: Colors.white)),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
