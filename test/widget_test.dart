import 'package:flutter_test/flutter_test.dart';
import 'package:woxelo_desktop/features/auth/data/app_user.dart';
import 'package:woxelo_desktop/features/projects/react_projects_controller.dart';
import 'package:woxelo_desktop/features/projects/widgets/react_project_card.dart';

void main() {
  group('cardStatusOf follows projectStatus()', () {
    CardProject site(Map j) => CardProject.reactWeb(reactSiteType, j);

    test('live, changes, building, failed, draft', () {
      expect(cardStatusOf(site({'slug': 'a', 'published': true, 'status': 'ready'})), CardStatus.live);
      expect(cardStatusOf(site({'slug': 'a', 'published': true, 'unpublished_changes': true})), CardStatus.changes);
      expect(cardStatusOf(site({'slug': 'a', 'published': true, 'status': 'generating'})), CardStatus.building);
      expect(cardStatusOf(site({'slug': 'a', 'status': 'failed'})), CardStatus.failed);
      expect(cardStatusOf(site({'slug': 'a'})), CardStatus.draft);
    });

    test('an unpublished site has no live url', () {
      expect(site({'slug': 'a', 'live_url': 'https://a.example'}).url, isEmpty);
      expect(site({'slug': 'a', 'published': true, 'live_url': 'https://a.example'}).url, 'https://a.example');
    });

    test('a converted app counts as published when its last build finished', () {
      final app = CardProject.reactConverter({
        'slug': 'shop',
        'color': '#10b981',
        'last_build': {'status': 'finished'},
      });
      expect(app.status, 'published');
      expect(app.appColor, isNotNull);
    });
  });

  test('money() drops cents on whole amounts', () {
    expect(money(120, 'USD'), r'$120');
    expect(money(19.5, 'USD'), r'$19.50');
  });

  test('AppUser reads package_id under every spelling', () {
    expect(AppUser.fromJson({'package_id': '4'}).packageId, 4);
    expect(AppUser.fromJson({'packageId': 2}).packageId, 2);
    expect(AppUser.fromJson({'package': {'id': 7}}).packageId, 7);
    expect(AppUser.fromJson({}).hasPackageId, isFalse);
  });
}
