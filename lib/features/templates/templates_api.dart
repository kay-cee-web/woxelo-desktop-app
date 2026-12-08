import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/i18n.dart';
import '../../core/network/api_client.dart';
import '../projects/widgets/react_project_card.dart' show TemplateProduct;

/// The template routes of createBuilderApi that the gallery's
/// reactTemplatesProvider, UseTemplateDialog and NewTemplateDialog don't
/// already cover:
///
///   POST {root}/{slug}/template  {name, category, description} → 201 { message, site }
///   PUT  {root}/{slug}/template  {name?, category?, description?}
///   DELETE {root}/{slug}         → { message } (a template is a normal project)
class TemplatesApi {
  TemplatesApi(this._api);

  final ApiClient _api;

  /// "Save as a template" (a copy goes to the gallery) or, with [editing],
  /// "Template details". Returns the server's message, if any.
  Future<String?> saveDetails(
    TemplateProduct product,
    String slug, {
    required bool editing,
    required String name,
    required String category,
    required String description,
  }) async {
    final path = '${product.apiRoot}/${Uri.encodeComponent(slug)}/template';
    final body = {'name': name, 'category': category, 'description': description};
    final data = editing
        ? await _api.put(path, body: body, fallback: 'Could not save the template.'.tr)
        : await _api.post(path, body: body, fallback: 'Could not save the template.'.tr);
    return _message(data);
  }

  /// Returns the server's message, if any.
  Future<String?> remove(TemplateProduct product, String slug) async =>
      _message(await _api.delete('${product.apiRoot}/${Uri.encodeComponent(slug)}',
          fallback: 'Could not delete this project.'.tr));

  static String? _message(Object? data) {
    final message = data is Map ? data['message'] : null;
    return message is String && message.isNotEmpty ? message : null;
  }
}

final templatesApiProvider = Provider<TemplatesApi>((ref) => TemplatesApi(ref.watch(apiClientProvider)));
