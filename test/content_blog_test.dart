import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/core/theme/theme_controller.dart';
import 'package:woxelo_desktop/features/content/blog/blog_api.dart';
import 'package:woxelo_desktop/features/content/blog/blog_categories_screen.dart';
import 'package:woxelo_desktop/features/content/blog/blog_html.dart';
import 'package:woxelo_desktop/features/content/blog/blog_posts_screen.dart';
import 'package:woxelo_desktop/features/shell/data/shell_data.dart';

class _FakeWorkspaces extends WorkspacesController {
  @override
  Future<WorkspacesState> build() async => const WorkspacesState(list: []);
}

class _FakeBlogApi implements BlogApi {
  final created = <Map<String, Object?>>[];
  final deleted = <Object>[];

  @override
  Future<List<BlogPost>> fetchPosts({int page = 1}) async => [
        BlogPost.fromJson({
          'id': 1,
          'title': 'Launch day',
          'description': '<p>We <strong>shipped</strong> it.</p>',
          'status': 'Published',
          'label': 'featured',
          'created_at': '2026-11-20T10:00:00Z',
          'category_id': 3,
          'project_id': 9,
        }),
        BlogPost.fromJson({'id': 2, 'title': 'Draft notes', 'status': 'draft', 'created_at': '2026-11-21T10:00:00Z'}),
      ];

  @override
  Future<List<BlogCategory>> fetchCategories({int page = 1}) async => [
        BlogCategory.fromJson({'id': 3, 'name': 'Product Updates', 'project_id': 9, 'status': 'Published'}),
        BlogCategory.fromJson({'id': 4, 'name': 'Guides', 'status': 'Pending', 'description': 'How-tos'}),
      ];

  @override
  Future<List<BlogProject>> fetchProjects() async => const [BlogProject(id: '9', name: 'Acme', type: 'website')];

  @override
  Future<Map<String, dynamic>> createCategory(Map<String, Object?> payload) async {
    created.add(payload);
    return {'id': 5, ...payload};
  }

  @override
  Future<Map<String, dynamic>> updateCategory(Object id, Map<String, Object?> payload) async => {'id': id, ...payload};

  @override
  Future<void> deleteCategory(Object id) async => deleted.add(id);

  @override
  Future<Map<String, dynamic>> createPost(Map<String, Object?> payload) async => {'id': 10, ...payload};

  @override
  Future<Map<String, dynamic>> updatePost(Object id, Map<String, Object?> payload) async => {'id': id, ...payload};

  @override
  Future<void> deletePost(Object id) async => deleted.add(id);

  @override
  Future<String> generateContent({required String prompt, required String title}) async => 'Generated';
}

Future<void> _pump(WidgetTester tester, Widget screen, {required bool dark, required _FakeBlogApi api}) async {
  tester.view.physicalSize = const Size(1360, 860);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      workspacesProvider.overrideWith(_FakeWorkspaces.new),
      blogApiProvider.overrideWithValue(api),
    ],
    child: MaterialApp(
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      home: Scaffold(body: screen),
    ),
  ));
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _wait(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';

    testWidgets('blog posts list + editor ($mode)', (tester) async {
      final api = _FakeBlogApi();
      await _pump(tester, const BlogPostsScreen(), dark: dark, api: api);

      expect(find.text('Blog Post Management'), findsWidgets);
      expect(find.text('Total Blogs'), findsOneWidget);
      expect(find.text('Launch day'), findsOneWidget);
      expect(find.text('We shipped it.'), findsOneWidget);
      expect(find.text('Featured'), findsOneWidget);
      expect(find.text('Nov 20, 2026'), findsOneWidget);

      await tester.tap(find.text('Create Blog Post').first);
      await _wait(tester);
      expect(find.text('Auto-saves as you type'), findsOneWidget);
      await tester.ensureVisible(find.text('Create Post'));
      await tester.pump();
      await tester.tap(find.text('Create Post'));
      await _wait(tester);
      expect(find.text('Title is required.'), findsWidgets);

      await tester.ensureVisible(find.text('AI Write'));
      await tester.pump();
      await tester.tap(find.text('AI Write'));
      await _wait(tester);
      expect(find.text('AI Writing Assistant'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _wait(tester);
      expect(find.text('Auto-saves as you type'), findsNothing);

      // Opening a post fills the form, description converted for editing.
      await tester.tap(find.text('Launch day'));
      await _wait(tester);
      expect(find.text('Edit Blog Post'), findsOneWidget);
      expect(find.text('We **shipped** it.'), findsOneWidget);
      expect(find.text('Product Updates'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('blog categories list + modal ($mode)', (tester) async {
      final api = _FakeBlogApi();
      await _pump(tester, const BlogCategoriesScreen(), dark: dark, api: api);

      expect(find.text('Blog Post Categories'), findsWidgets);
      expect(find.text('Product Updates'), findsOneWidget);
      expect(find.text('How-tos'), findsOneWidget);

      await tester.tap(find.text('Create Category').first);
      await _wait(tester);
      expect(find.text('Create a New Blog Category'), findsOneWidget);
      expect(find.text('Select Project'), findsOneWidget);
      await tester.tap(find.text('Create'));
      await _wait(tester);
      expect(api.created, isEmpty);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _wait(tester);
      expect(find.text('Create a New Blog Category'), findsNothing);

      await tester.tap(find.byTooltip('Delete category').first);
      await _wait(tester);
      expect(find.text('Delete category'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Delete category').last);
      await tester.pump();
      expect(tester.takeException(), isNull);
      await _wait(tester);
      expect(api.deleted, isNotEmpty);
      expect(find.text('Category deleted successfully!'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  test('html round trip', () {
    const html = '<h2>Title</h2><p>One <strong>bold</strong> and <em>it</em>.</p><ul><li><p>a</p></li><li><p>b</p></li></ul>';
    final md = htmlToMarkdown(html);
    expect(md, '## Title\n\nOne **bold** and *it*.\n\n- a\n- b');
    expect(markdownToHtml(md), html);
    expect(stripHtml('<p>Hello</p><p>world &amp; you</p>'), 'Hello world & you');
    expect(aiTextToHtml('a\n\nb\nc'), '<p>a</p><p>b<br/>c</p>');
  });
}
