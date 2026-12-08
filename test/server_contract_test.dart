import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:woxelo_desktop/core/network/api_client.dart';
import 'package:woxelo_desktop/core/network/api_exception.dart';
import 'package:woxelo_desktop/core/storage/session_store.dart';
import 'package:woxelo_desktop/features/content/products/products_data.dart';
import 'package:woxelo_desktop/features/content/real_estate/real_estate_api.dart';

/// What the real server was found to insist on (docs/server-issues.md), kept
/// from being dropped again: the fakes elsewhere accept anything.
class _Session extends SessionStore {
  @override
  String? get token => null;
}

(ApiClient, List<RequestOptions>) _client(Object answer) {
  final sent = <RequestOptions>[];
  final client = ApiClient(_Session());
  client.dio.interceptors.add(InterceptorsWrapper(onRequest: (o, handler) {
    sent.add(o);
    handler.resolve(Response(requestOptions: o, statusCode: 200, data: answer));
  }));
  return (client, sent);
}

Map<String, String> _fields(RequestOptions o) => {for (final f in (o.data as FormData).fields) f.key: f.value};

const _listing = ListingSubmit(
  projectId: '1', category: '2', featureImage: 'https://x/main.png', otherImages: [], publishStatus: 'Pending', label: '', //
  videoUrl: '', title: 'T', hashTags: '', description: 'D', price: '1', priceCurrency: 'USD', propertyType: 'House',
  propertyStatus: 'For Sale', bedrooms: '1', bathrooms: '1', squareFeet: '1', country: 'UK', city: 'L', features: '', address: 'A',
  contactName: 'N', contactEmail: 'e@example.com', contactPhone: '1',
);

ApiException _error(int status, Object body) {
  final o = RequestOptions(path: '/x');
  return ApiException.fromDio(
    DioException(requestOptions: o, response: Response(requestOptions: o, statusCode: status, data: body), type: DioExceptionType.badResponse),
    fallback: 'Could not save.',
  );
}

void main() {
  test('editing a category sends its status', () async {
    final (client, sent) = _client({'category': {'id': 1}});
    await ProductsApi(client).updateCategory(1, const CategoryForm(projectId: '3', categoryName: 'A', status: 'Pending'));
    await RealEstateApi(client).updateCategory(1, name: 'A', description: '', projectId: '3', status: 'Pending');
    expect([for (final o in sent) (o.data as Map)['status']], ['Pending', 'Pending']);
  });

  test('the main image stands in when there are no others', () async {
    final (client, sent) = _client({'product': {'id': 1}, 'property': {'id': 1}});
    final product = ProductForm(projectId: '1', category: '2', productImage: 'https://x/main.png', productName: 'P');
    await ProductsApi(client).createProduct(product);
    await ProductsApi(client).updateProduct(1, product);
    await ProductsApi(client).createProduct(product.copy()..otherImages = ['https://x/a.png', 'https://x/b.png']);
    await RealEstateApi(client).createProperty(_listing);
    await RealEstateApi(client).updateProperty(1, _listing);
    expect([for (final o in sent) _fields(o)['other_images']], [
      'https://x/main.png',
      'https://x/main.png',
      'https://x/a.png,https://x/b.png',
      'https://x/main.png',
      'https://x/main.png',
    ]);
  });

  test("the server's own code and SQL are not shown; its words are", () {
    for (final raw in [
      r'Call to undefined method App\Models\Workspace::hasRoomForLegalPages()',
      r'Class "App\Http\Controllers\Course" not found',
      r'Method App\Http\Controllers\BlogpostController::update does not exist.',
      "SQLSTATE[23000]: Integrity constraint violation: 1048 Column 'description' cannot be null",
    ]) {
      expect(_error(500, {'message': raw}).message, 'Could not save.', reason: raw);
    }
    expect(_error(500, {'error': 'The status field is required.'}).message, 'The status field is required.');
    expect(_error(403, {'message': 'This workspace has reached its integration limit'}).message, 'This workspace has reached its integration limit');
    expect(_error(422, {'message': 'New files go under src/ (.jsx, .css).'}).message, 'New files go under src/ (.jsx, .css).');
    expect(_error(422, {'message': 'Invalid', 'errors': {'name': ['The name is taken.']}}).message, 'The name is taken.');
  });
}
