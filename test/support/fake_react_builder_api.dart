import 'package:flutter/material.dart';
import 'package:woxelo_desktop/features/react_builder/builder_preview.dart';
import 'package:woxelo_desktop/features/react_builder/react_builder_api.dart';

/// A [ReactBuilderApi] that answers from memory. Override (or subclass and
/// override) whatever a test needs; anything else throws, so an unexpected
/// request fails loudly.
class FakeReactBuilderApi implements ReactBuilderApi {
  FakeReactBuilderApi({
    this.product = ReactProduct.site,
    this.site,
    List<ReactChat>? chats,
    List<ReactFile>? files,
    List<Map<String, dynamic>>? screenList,
  }) : chats = chats ?? [],
       fileList = files ?? [],
       screenList = screenList ?? [];

  @override
  final ReactProduct product;

  ReactSite? site;
  List<ReactChat> chats;
  List<ReactFile> fileList;
  List<Map<String, dynamic>> screenList;

  /// Every call, as `name` or `name:arg`.
  final calls = <String>[];

  /// The record a chat answers with; defaults to [site] marked queued.
  ReactSite? Function(String message)? onChat;

  @override
  String path(String slug, [String rest = '']) => '${product.root}/$slug$rest';

  @override
  ReactSite? recordFrom(Object? data) => data is Map ? ReactSite.from(data[product.one]) : null;

  @override
  Future<({ReactSite? site, List<ReactChat> chats})> get(String slug) async {
    calls.add('get');
    return (site: site, chats: chats.reversed.toList());
  }

  @override
  Future<ReactSite?> chat(String slug, String message, {String? model, Map<String, dynamic> context = const {}}) async {
    calls.add('chat:$message');
    final next = onChat != null ? onChat!(message) : site?.copyWith({'status': 'queued'});
    if (next != null) site = next;
    return next;
  }

  @override
  Future<List<ReactFile>> files(String slug) async {
    calls.add('files');
    return fileList;
  }

  @override
  Future<List<Map<String, dynamic>>> screens(String slug) async {
    calls.add('screens');
    return screenList;
  }

  @override
  Future<ReactSite?> rebuild(String slug) async {
    calls.add('rebuild');
    return site?.copyWith({'status': 'queued'});
  }

  @override
  Future<List<Map<String, dynamic>>> versions(String slug) async {
    calls.add('versions');
    return const [];
  }

  @override
  Future<Map<String, dynamic>> appSettings(String slug) async {
    calls.add('appSettings');
    return {};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('FakeReactBuilderApi: ${invocation.memberName} was not expected');
}

/// A site record with sensible defaults.
ReactSite fakeSite({
  String slug = 'acme',
  String name = 'Acme Bakery',
  String status = 'ready',
  String previewUrl = 'https://preview.example/acme',
  bool published = false,
  Map<String, dynamic> extra = const {},
}) => ReactSite({
  'slug': slug,
  'name': name,
  'status': status,
  'preview_url': previewUrl,
  'published': published,
  'updated_at': '2026-11-30T10:00:00Z',
  'project_id': 42,
  ...extra,
});

/// Draws the preview as its address, so tests can read what would load.
Widget fakePreviewSurface(BuildContext context, PreviewRequest request) =>
    ColoredBox(color: Colors.white, child: Center(child: Text('PREVIEW ${request.url} #${request.reloadToken}')));
