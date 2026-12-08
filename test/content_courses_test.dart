import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:woxelo_desktop/core/network/api_client.dart';
import 'package:woxelo_desktop/core/storage/session_store.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/core/theme/theme_controller.dart';
import 'package:woxelo_desktop/features/content/courses/course_categories_screen.dart';
import 'package:woxelo_desktop/features/content/courses/course_steps.dart';
import 'package:woxelo_desktop/features/content/courses/course_wizard.dart';
import 'package:woxelo_desktop/features/content/courses/courses_api.dart';
import 'package:woxelo_desktop/features/content/courses/courses_screen.dart';
import 'package:woxelo_desktop/features/shell/data/shell_data.dart';

final _courses = <Json>[
  {
    'id': 1,
    'name': 'Flutter Basics',
    'description': 'Learn widgets.',
    'difficulty': 'beginner',
    'language': 'english',
    'pricing_type': 'paid',
    'price': '49',
    'status': 'published',
    'label': 'top_rated',
    'course_format': 'self-paced',
    'category_id': 7,
    'project_id': 3,
    'created_at': '2026-11-20T10:00:00.000000Z',
    'modules': [
      {
        'title': 'Intro',
        'description': 'Start here',
        'lessons': [
          {'title': 'Welcome', 'type': 'Video', 'duration_minutes': 5, 'content_url': 'https://youtu.be/x', 'is_preview': 1},
        ],
      },
    ],
  },
  {'id': 2, 'title': 'Draft Course', 'pricing_type': 'free', 'status': 'pending'},
];

final _categories = <Json>[
  {'id': 7, 'name': 'Development', 'description': 'Code things', 'status': 'published', 'platform_type': 'web', 'created_at': '2026-11-01T10:00:00Z'},
  {'id': 8, 'name': 'Design', 'status': 'pending'},
];

class _FakeApi extends CoursesApi {
  _FakeApi() : super(ApiClient(SessionStore()));

  @override
  Future<List<Json>> fetchCourses() async => _courses;
  @override
  Future<List<Json>> fetchCourseCategories([int page = 1]) async => _categories;
  @override
  Future<List<Json>> fetchProjects() async => [
        {'id': 3, 'name': 'Acme Site', 'type': 'website'},
      ];
  @override
  Future<String> deleteCourse(Object id) async => 'ok';
}

class _FakeWorkspaces extends WorkspacesController {
  @override
  Future<WorkspacesState> build() async => const WorkspacesState(list: []);
}

Future<Widget> _app(Widget screen, {required bool dark}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  return ProviderScope(
    overrides: [
      coursesApiProvider.overrideWithValue(_FakeApi()),
      workspacesProvider.overrideWith(_FakeWorkspaces.new),
      sharedPreferencesProvider.overrideWithValue(prefs),
    ],
    child: MaterialApp(
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      home: Scaffold(body: screen),
    ),
  );
}

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  Future<void> setSize(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1360, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  for (final dark in [false, true]) {
    final theme = dark ? 'dark' : 'light';

    testWidgets('course management list, wizard and modals ($theme)', (tester) async {
      await setSize(tester);
      await tester.pumpWidget(await _app(const CoursesScreen(), dark: dark));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Course Management'), findsWidgets);
      expect(find.text('Flutter Basics'), findsOneWidget);
      expect(find.text('Draft Course'), findsOneWidget);
      expect(find.text('\$49'), findsOneWidget);
      expect(find.text('1 module · 1 lesson'), findsOneWidget);
      expect(find.text('Top rated'), findsOneWidget);
      expect(find.text('Enrollments'), findsOneWidget);

      // Pricing filter.
      await tester.tap(find.text('Free').first);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Flutter Basics'), findsNothing);
      await tester.tap(find.text('Any price'));
      await tester.pump(const Duration(milliseconds: 200));

      // New course: step gating.
      await tester.tap(find.text('Create Course').first);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Create New Course'), findsOneWidget);
      expect(find.text('Auto-saves as you type'), findsOneWidget);
      expect(find.textContaining('Still needed before the next step'), findsOneWidget);
      await tester.ensureVisible(find.text('AI Write').first);
      await tester.pump();
      await tester.tap(find.text('AI Write').first);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('AI Writing Assistant'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Create New Course'), findsNothing);

      // Edit an existing course and walk to the last step.
      await tester.tap(find.text('Flutter Basics'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Edit Course'), findsOneWidget);
      expect(find.textContaining('Still needed'), findsNothing);
      await tester.tap(find.text('Next Step'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Module 1: Intro'), findsOneWidget);
      expect(find.text('Welcome'), findsOneWidget);
      expect(find.text('Free Preview'), findsOneWidget);

      await tester.tap(find.text('Add Lesson'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Add New Lesson'), findsOneWidget);
      expect(find.text('Media URL (YouTube, Vimeo, PDF link, etc.) *'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Add New Lesson'), findsNothing);

      await tester.tap(find.text('Add Module'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Add New Module'), findsOneWidget);
      await tester.enterText(find.descendant(of: find.byType(AddModuleModal), matching: find.byType(TextField)).first, 'Advanced');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Module 2: Advanced'), findsOneWidget);
      expect(find.textContaining('A lesson in every module'), findsOneWidget);
      await tester.tap(find.byTooltip('Delete module').last);
      await tester.pump(const Duration(milliseconds: 200));

      await tester.tap(find.text('Next Step'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Pricing Settings'), findsOneWidget);
      expect(find.text('Price *'), findsOneWidget);
      await tester.tap(find.text('Next Step'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Course Completion Checklist'), findsOneWidget);
      expect(find.text('Save Changes'), findsWidgets);
      expect(find.text('Save as Draft'), findsNothing);

      await tester.tap(find.byTooltip('Close').first);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));

      // Delete confirmation.
      await tester.tap(find.byTooltip('Delete course').first);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Delete course'), findsWidgets);
      await tester.tap(find.text('Cancel'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('course categories list and drawer ($theme)', (tester) async {
      await setSize(tester);
      await tester.pumpWidget(await _app(const CourseCategoriesScreen(), dark: dark));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Course Categories'), findsWidgets);
      expect(find.text('Development'), findsOneWidget);
      expect(find.text('Design'), findsOneWidget);
      expect(find.text('Total Categories'), findsOneWidget);
      expect(find.text('November 1, 2026'), findsOneWidget);

      await tester.tap(find.text('Create Category').first);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Create a New Course Category'), findsOneWidget);
      expect(find.text('POWERED BY TINY'), findsOneWidget);
      expect(find.text('0 WORDS'), findsOneWidget);
      await tester.ensureVisible(find.text('Cancel'));
      await tester.pump();
      await tester.tap(find.text('Cancel'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));

      await tester.tap(find.text('Development'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Edit Course Category'), findsOneWidget);
      expect(find.text('2 WORDS'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Edit Course Category'), findsNothing);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  test('course payload matches the web FormData', () {
    final w = courseToWizard(_courses.first);
    final fields = buildCourseFields(w.form, w.modules, {...w.pricing, 'urlSlug': ''}, now: DateTime.utc(2026, 1, 2, 3, 4, 5));
    final map = {for (final f in fields) f.key: f.value};
    expect(map['name'], 'Flutter Basics');
    expect(map['category_id'], '7');
    expect(map['price'], '49');
    expect(map['slug'], 'flutter-basics');
    expect(map['published_at'], '2026-01-02 03:04:05');
    expect(map['currency'], 'USD');
    // What the server insists on, filled from what was written.
    expect(map['max_students'], '$noStudentLimit');
    for (final k in ['objectives', 'prerequisites', 'tags', 'seo_title', 'seo_description', 'social_share_text']) {
      expect(map[k], isNotEmpty, reason: k);
    }
    final text = {
      for (final f in buildCourseFields(w.form, [
        {'title': 'M', 'lessons': [{'title': 'Read this', 'type': 'Text'}]},
      ], const {}))
        f.key: f.value,
    };
    expect(text['modules[0][description]'], 'M');
    expect(text['modules[0][lessons][0][content_url]'], noLessonUrl);
    expect(map['modules[0][lessons][0][preview_access]'], '1');
    expect(map['modules[0][lessons][0][content_url]'], 'https://youtu.be/x');
    expect(map['modules[0][lessons][0][duration_minutes]'], '5');
    expect(missingForStep(1, defaultCourseForm(), [], {}), contains('Course title'));
    expect(slugify('  Hello, World!  '), 'hello-world');
    expect(FormData().fields, isEmpty);
  });
}
