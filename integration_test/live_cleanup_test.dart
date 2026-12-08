import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:woxelo_desktop/core/network/api_exception.dart';
import 'package:woxelo_desktop/features/shell/data/shell_data.dart';

import 'support/live_crud.dart';

/// Deletes what the write tests may have left behind: only rows whose name
/// starts with [marker], in the workspace that is active.
///
///   flutter test integration_test/live_cleanup_test.dart -d windows
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('remove leftovers of the write tests', (tester) async {
    final t = LiveCrud(tester);
    await t.start();
    const lists = {
      '/blog-posts': '/blog-posts',
      '/blog-categories': '/blog-categories',
      '/products': '/products',
      '/product-categories': '/product-categories',
      '/courses': '/courses',
      '/course-categories': '/course-categories',
      '/realestate-properties': '/realestate-properties',
      '/realestate-categories': '/realestate-categories',
      '/live-chats': '/live-chats',
      '/ada-compliances': '/ada-compliances',
      '/lists': '/lists',
      '/contacts': '/delete-contact',
      '/mail-accounts': '/mail-accounts',
      '/autopilots': '/autopilots',
      '/react-sites': '/react-sites',
      '/react-apps': '/react-apps',
      '/react-funnels': '/react-funnels',
      '/app-converters': '/app-converters',
    };
    final left = <String>[];
    for (final MapEntry(key: path, value: deletePath) in lists.entries) {
      try {
        final data = await t.client.get(path);
        for (final row in _rows(data)) {
          final name = '${row['name'] ?? row['title'] ?? row['list_name'] ?? row['first_name'] ?? row['sendername'] ?? ''}';
          if (!name.startsWith(marker)) continue;
          final id = path.startsWith('/react') || path == '/app-converters' ? row['slug'] : row['id'];
          try {
            await t.client.delete('$deletePath/$id');
            t.log('DELETED $path $id $name');
          } on ApiException catch (e) {
            left.add('$path $id $name: ${e.message}');
          }
        }
      } on ApiException catch (e) {
        t.log('COULD NOT READ $path: ${e.statusCode} ${e.message}');
      }
    }
    // A course can be named by id only when its row never got a title.
    for (final w in (await t.container.read(workspacesProvider.future)).list.where((w) => w.name.startsWith(marker))) {
      left.add('workspace ${w.id} ${w.name}');
    }
    t.log('LEFT ${left.length}');
    for (final l in left) {
      t.log('LEFT $l');
    }
  });
}

/// Every map with an id anywhere in the answer's first lists.
Iterable<Map<dynamic, dynamic>> _rows(Object? data, [int depth = 0]) sync* {
  if (depth > 4) return;
  if (data is List) {
    for (final e in data) {
      if (e is Map && e.containsKey('id')) yield e;
    }
  } else if (data is Map) {
    for (final v in data.values) {
      if (v is List || v is Map) yield* _rows(v, depth + 1);
    }
  }
}
