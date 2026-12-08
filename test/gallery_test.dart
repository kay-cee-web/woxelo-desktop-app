import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/features/gallery/gallery_api.dart';
import 'package:woxelo_desktop/features/gallery/gallery_screen.dart';
import 'package:woxelo_desktop/features/gallery/image_editors.dart';
import 'package:woxelo_desktop/features/gallery/image_gallery.dart';

class _FakeApi extends GalleryApi {
  _FakeApi() : super(null);

  final searches = <String>[];
  final deleted = <Object>[];

  @override
  Future<GalleryPage> fetchGallery({required String type, int page = 1, int perPage = 20}) async => GalleryPage(
        [
          MediaItem(id: 2, url: 'https://cdn.test/two.png', thumbnail: '', name: 'two.png', alt: 'two.png', type: type),
          MediaItem(id: 1, url: 'https://cdn.test/one.png', thumbnail: '', name: 'one.png', alt: 'one.png', type: type),
        ],
        GalleryPagination(currentPage: page, perPage: perPage, total: 2, lastPage: 1),
      );

  @override
  Future<List<MediaItem>> searchPexels({
    required String query,
    required bool videos,
    int perPage = 100,
    String? orientation,
    String? size,
    String? color,
    bool explainUnauthorized = false,
  }) async {
    searches.add(query);
    return [
      for (var i = 0; i < 6; i++)
        MediaItem(
          id: i,
          url: 'https://pexels.test/$i.jpg',
          thumbnail: '',
          photographer: 'Photographer $i',
          alt: 'Photo $i',
          source: 'pexels',
          aspect: i.isEven ? 1.5 : .75,
        ),
    ];
  }

  @override
  Future<void> delete(Object id) async => deleted.add(id);

  @override
  Future<Uint8List> removeBackground(String imageUrl, {CancelToken? cancelToken}) async =>
      throw const GalleryError('Server error 500');

  @override
  Future<Uint8List> fetchBytes(String url) async => throw const GalleryError('offline');
}

Widget _app({required bool dark, required Widget home, required _FakeApi api}) => ProviderScope(
      overrides: [galleryApiProvider.overrideWithValue(api)],
      child: MaterialApp(
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: dark ? ThemeMode.dark : ThemeMode.light,
        home: Scaffold(body: home),
      ),
    );

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  Future<void> setSize(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1360, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';

    testWidgets('modal: tabs, URL paste, Esc closes ($mode)', (tester) async {
      await setSize(tester);
      final api = _FakeApi();
      Object? result = 'pending';
      await tester.pumpWidget(_app(
        dark: dark,
        api: api,
        home: Builder(
          builder: (context) => GestureDetector(
            onTap: () async => result = await showImageGallery(context),
            child: const Text('open'),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await settle(tester);

      expect(find.text('Image Library'), findsOneWidget);
      expect(find.text('Click any image to configure and insert'), findsOneWidget);
      expect(api.searches, ['high resolution landscape']);
      expect(find.text('By Photographer 0'), findsOneWidget);
      expect(find.text('6'), findsOneWidget); // Search Results count
      expect(find.text('2'), findsOneWidget); // My Images total

      await tester.enterText(find.byType(TextField), 'https://example.com/cat.png');
      await tester.pump();
      expect(find.text('URL detected'), findsOneWidget);
      expect(find.text('Add URL'), findsOneWidget);
      await tester.tap(find.text('Add URL'));
      await settle(tester);
      expect(find.text('7'), findsOneWidget);

      await tester.tap(find.text('My Images'));
      await settle(tester);
      expect(find.text('two.png'), findsOneWidget);

      await tester.tap(find.text('Upload'));
      await settle(tester);
      expect(find.text('Drop image here or click to upload'), findsOneWidget);
      expect(find.text('JPG, PNG, GIF • Max 5MB'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);
      expect(find.text('Click any image to configure and insert'), findsNothing);
      expect(result, isNull);

      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('modal: select → properties → insert ($mode)', (tester) async {
      await setSize(tester);
      final api = _FakeApi();
      GalleryImage? result;
      await tester.pumpWidget(_app(
        dark: dark,
        api: api,
        home: Builder(
          builder: (context) => GestureDetector(
            onTap: () async => result = await showImageGallery(context),
            child: const Text('open'),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await settle(tester);

      await tester.tap(find.text('Configure & Insert').first, warnIfMissed: false);
      await settle(tester);
      expect(find.text('Image Properties'), findsOneWidget);
      expect(find.text('Corner Radius'), findsOneWidget);
      await tester.tap(find.text('Right'));
      await tester.pump();
      await tester.tap(find.text('Insert Image'));
      await settle(tester);

      expect(result, isA<GalleryImageWithProperties>());
      final props = (result! as GalleryImageWithProperties).properties;
      expect(result!.url, startsWith('https://pexels.test/'));
      expect(result!.source, 'pexels');
      expect(props.align, 'right');
      expect(props.borderRadius, '8px');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('modal: directSelect resolves straight away ($mode)', (tester) async {
      await setSize(tester);
      final api = _FakeApi();
      GalleryImage? result;
      await tester.pumpWidget(_app(
        dark: dark,
        api: api,
        home: Builder(
          builder: (context) => GestureDetector(
            onTap: () async => result = await showImageGallery(context, directSelect: true),
            child: const Text('open'),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await settle(tester);
      await tester.tap(find.text('My Images'));
      await settle(tester);
      await tester.tap(find.text('Configure & Insert').first, warnIfMissed: false);
      await settle(tester);
      expect(result?.url, 'https://cdn.test/two.png');
      expect(result?.source, 'gallery');
      expect(result, isNot(isA<GalleryImageWithProperties>()));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('editors render: background removal error, crop loading ($mode)', (tester) async {
      await setSize(tester);
      final api = _FakeApi();
      const image = MediaItem(id: 1, url: 'https://cdn.test/a.png', thumbnail: '', name: 'a.png');
      await tester.pumpWidget(_app(
        dark: dark,
        api: api,
        home: Builder(
          builder: (context) => Column(children: [
            GestureDetector(onTap: () => showBgRemoval(context, image), child: const Text('bg')),
            GestureDetector(onTap: () => showCrop(context, image), child: const Text('crop')),
          ]),
        ),
      ));
      await tester.tap(find.text('bg'));
      await settle(tester);
      expect(find.text('Remove Background'), findsOneWidget);
      expect(find.text('Processing failed'), findsOneWidget);
      expect(find.text('Server error 500'), findsOneWidget);
      expect(find.text('Try Again'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);
      expect(find.text('Remove Background'), findsNothing);

      await tester.tap(find.text('crop'));
      await settle(tester);
      expect(find.text('Crop Image'), findsOneWidget);
      expect(find.text('16:9'), findsOneWidget);
      expect(find.text('Failed to load image.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('gallery page renders and pages the library ($mode)', (tester) async {
      await setSize(tester);
      final api = _FakeApi();
      await tester.pumpWidget(_app(dark: dark, api: api, home: const GalleryScreen()));
      await settle(tester);

      expect(find.text('Image Library'), findsOneWidget);
      expect(find.text('Search Pexels for free photos and videos'), findsOneWidget);
      expect(find.text('All Sizes'), findsOneWidget);
      expect(find.text('All Colors'), findsOneWidget);
      expect(find.text('Docs'), findsOneWidget);

      await tester.tap(find.text('Image'));
      await settle(tester);
      expect(find.text('two.png'), findsWidgets);
      expect(find.text('20 / page'), findsOneWidget);

      await tester.tap(find.text('Upload'));
      await settle(tester);
      expect(find.text('Drop a file here or click to upload'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
