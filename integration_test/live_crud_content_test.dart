import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:woxelo_desktop/features/content/blog/blog_api.dart';
import 'package:woxelo_desktop/features/content/courses/course_wizard.dart' show defaultCourseForm;
import 'package:woxelo_desktop/features/content/courses/courses_api.dart';
import 'package:woxelo_desktop/features/content/products/products_data.dart';
import 'package:woxelo_desktop/features/content/real_estate/real_estate_api.dart';

import 'support/live_crud.dart';

const _image = 'https://images.pexels.com/photos/1640777/pexels-photo-1640777.jpeg?w=200';

/// Content (blog, products, courses, real estate) on the real account: made,
/// read back, changed, read back, deleted. See support/live_crud.dart.
///
///   flutter test integration_test/live_crud_content_test.dart -d windows
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('content: create, update, delete', (tester) async {
    final t = LiveCrud(tester);
    await t.start();
    try {
      await _blog(t);
      await _products(t);
      await _courses(t);
      await _realEstate(t);
    } finally {
      await t.finish();
    }
    expect(t.failures, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 15)));
}

/// Rows over every page the list may have, up to a few.
Future<List<T>> _pages<T>(Future<List<T>> Function(int page) read) async {
  final all = <T>[];
  for (var page = 1; page <= 6; page++) {
    final rows = await read(page);
    // Some lists ignore the page and answer the same rows again.
    if (rows.isEmpty || (all.isNotEmpty && _idOf(all.first) == _idOf(rows.first))) break;
    all.addAll(rows);
  }
  return all;
}

Object? _idOf(Object? row) => row is Map ? '${row['id']}' : '${(row as dynamic).id}';

Future<void> _blog(LiveCrud t) async {
  t.log('BLOG');
  final api = t.container.read(blogApiProvider);
  final projects = await t.step('blog: projects', api.fetchProjects) ?? const [];
  if (projects.isEmpty) return t.skip('blog', 'no project to attach to');
  final project = projects.first.id;
  const what = 'blog category';

  final category = await t.step('blog category: create', () async {
    final made = await api.createCategory({'name': '$marker category', 'description': 'made by a test', 'project_id': project, 'status': 'Published'});
    t.undo(what, () => api.deleteCategory(made['id'] as Object));
    expect(made['name'], '$marker category');
    return made['id'] as Object;
  });
  if (category == null) return;
  await t.step('blog category: update', () async {
    await api.updateCategory(category, {'name': '$marker category 2', 'description': 'changed', 'project_id': project, 'status': 'Published'});
    final rows = await _pages((p) => api.fetchCategories(page: p));
    expect(rows.where((c) => '${c.id}' == '$category').single.name, '$marker category 2');
  });

  final post = await t.step('blog post: create', () async {
    final made = await api.createPost({
      'title': '$marker post', 'description': '<p>Hello</p>', 'status': 'Pending', 'category_id': '$category', //
      'label': 'featured', 'tags': 'test', 'project_id': project, 'schedule_datetime': '', 'image_url': _image,
    });
    t.undo('blog post', () => api.deletePost(made['id'] as Object));
    return made['id'] as Object;
  });
  if (post != null) {
    await t.step('blog post: update', () async {
      await api.updatePost(post, {
        'title': '$marker post 2', 'description': '<p>Changed</p>', 'status': 'Pending', 'category_id': '$category', //
        'label': 'featured', 'tags': 'test', 'project_id': project, 'schedule_datetime': '', 'image_url': _image,
      });
      final rows = await _pages((p) => api.fetchPosts(page: p));
      expect(rows.where((p) => '${p.id}' == '$post').single.title, '$marker post 2');
    }, serverBug: 'BlogpostController has no update method');
    await t.step('blog post: delete', () async {
      await api.deletePost(post);
      t.undone('blog post');
      final rows = await _pages((p) => api.fetchPosts(page: p));
      expect(rows.where((p) => '${p.id}' == '$post'), isEmpty);
    });
  }
  await t.step('blog category: delete', () async {
    await api.deleteCategory(category);
    t.undone(what);
    final rows = await _pages((p) => api.fetchCategories(page: p));
    expect(rows.where((c) => '${c.id}' == '$category'), isEmpty);
  });
}

Future<void> _products(LiveCrud t) async {
  t.log('PRODUCTS');
  final api = t.container.read(productsApiProvider);
  final projects = await t.step('products: projects', api.fetchProjects) ?? const [];
  if (projects.isEmpty) return t.skip('products', 'no project to attach to');
  final project = '${projects.first['id']}';

  final category = await t.step('product category: create', () async {
    final made = await api.createCategory(CategoryForm(projectId: project, categoryName: '$marker category', categoryDescription: 'made by a test'));
    t.undo('product category', () => api.deleteCategory(made['id'] as Object));
    return made['id'] as Object;
  });
  if (category == null) return;
  await t.step('product category: update', () async {
    await api.updateCategory(category, CategoryForm(projectId: project, categoryName: '$marker category 2', categoryDescription: 'changed'));
    final rows = await _pages((p) => api.fetchCategories(page: p));
    expect(rows.where((c) => '${c['id']}' == '$category').single['name'], '$marker category 2');
  });

  ProductForm form(String name, String price) => ProductForm(
        projectId: project, category: '$category', productImage: _image, actualPrice: price, discountPrice: '5', //
        currency: 'US Dollar (USD) - \$', publishStatus: 'Pending', productName: name, productTags: 'test', productDescription: 'A test product.',
      );
  final product = await t.step('product: create', () async {
    final made = await api.createProduct(form('$marker product', '10'));
    t.undo('product', () => api.deleteProduct(made['id'] as Object));
    return made['id'] as Object;
  });
  if (product != null) {
    Future<Map<String, dynamic>?> row() async =>
        (await _pages((p) async => (await api.fetchProducts(page: p)).rows)).where((p) => '${p['id']}' == '$product').firstOrNull;
    await t.step('product: update', () async {
      await api.updateProduct(product, form('$marker product 2', '12'));
      final saved = await row();
      expect(saved?['name'], '$marker product 2');
      expect(num.parse('${saved?['base_price']}'), 12);
    });
    await t.step('product: delete', () async {
      await api.deleteProduct(product);
      t.undone('product');
      expect(await row(), isNull);
    });
  }
  await t.step('product category: delete', () async {
    await api.deleteCategory(category);
    t.undone('product category');
    final rows = await _pages((p) => api.fetchCategories(page: p));
    expect(rows.where((c) => '${c['id']}' == '$category'), isEmpty);
  });
}

Future<void> _courses(LiveCrud t) async {
  t.log('COURSES');
  final api = t.container.read(coursesApiProvider);
  final projects = await t.step('courses: projects', api.fetchProjects) ?? const [];
  if (projects.isEmpty) return t.skip('courses', 'no project to attach to');
  final project = projects.first;
  final item = project['item'];
  Map<String, dynamic> cat(String name) => {
        'name': name, 'description': 'made by a test', 'project_id': '${project['id']}', //
        'platform_type': (item is Map ? item['website_type'] : null) ?? project['type'] ?? '', 'status': 'Published',
      };

  // The server can't delete a course category (a 500 of its own), so one that
  // is already there is used again instead of leaving another behind.
  final category = await t.step('course category: create', () async {
    final old = (await _pages(api.fetchCourseCategories)).where((c) => '${c['name']}'.startsWith(marker)).firstOrNull;
    if (old != null) return old['id'] as Object;
    final made = await api.createCourseCategory(cat('$marker category'));
    t.undo('course category', () async => api.deleteCourseCategory(made['id'] as Object));
    return made['id'] as Object;
  });
  if (category == null) return;
  await t.step('course category: update', () async {
    await api.updateCourseCategory(category, cat('$marker category 2'));
    final rows = await _pages(api.fetchCourseCategories);
    expect(rows.where((c) => '${c['id']}' == '$category').first['name'], '$marker category 2');
  });

  Map<String, dynamic> form(String title) => {
        ...defaultCourseForm(),
        'courseTitle': title, 'description': 'A test course.', 'category': '$category', 'difficulty': 'beginner', //
        'project': '${project['id']}', 'projectType': '${project['type'] ?? ''}', 'language': 'English', 'thumbnailPreview': _image,
      };
  final modules = <Map<String, dynamic>>[
    {
      'id': 1, 'title': 'Module 1', 'description': '', //
      'lessons': [
        {'id': 1, 'title': 'Lesson 1', 'type': 'Text', 'content': 'Hello', 'duration_minutes': '5'},
        {'id': 2, 'title': 'Lesson 2', 'type': 'Video', 'contentUrl': 'https://www.youtube.com/watch?v=dQw4w9WgXcQ'},
      ],
    },
  ];
  final pricing = <String, dynamic>{'pricingType': 'free', 'price': '0', 'currency': 'USD'};
  final course = await t.step('course: create', () async {
    // The server can't delete one either, so one that is there is used again.
    final old = (await api.fetchCourses()).where((c) => '${c['title']}'.startsWith(marker)).firstOrNull;
    if (old != null) return old['id'] as Object;
    final made = await api.createCourse(courseFormData(form('$marker course'), modules, pricing));
    final id = made.course['id'] as Object;
    t.undo('course', () async => api.deleteCourse(id));
    return id;
  });
  if (course != null) {
    await t.step('course: update', () async {
      await api.updateCourse(course, courseFormData(form('$marker course 2'), modules, pricing));
      final row = (await api.fetchCourses()).where((c) => '${c['id']}' == '$course').first;
      expect('${row['title'] ?? row['courseTitle'] ?? row['course_title']}', '$marker course 2');
    });
    await t.step('course: delete', () async {
      await api.deleteCourse(course);
      t.undone('course');
      expect((await api.fetchCourses()).where((c) => '${c['id']}' == '$course'), isEmpty);
    }, serverBug: 'DELETE /courses/{id} answers "Delete failed" for a course with lessons');
  }
  await t.step('course category: delete', () async {
    await api.deleteCourseCategory(category);
    t.undone('course category');
    expect((await _pages(api.fetchCourseCategories)).where((c) => '${c['id']}' == '$category'), isEmpty);
  }, serverBug: 'the course category controller misses its Course import');
}

Future<void> _realEstate(LiveCrud t) async {
  t.log('REAL ESTATE');
  final api = t.container.read(realEstateApiProvider);
  final projects = await t.step('real estate: projects', api.fetchProjects) ?? const [];
  if (projects.isEmpty) return t.skip('real estate', 'no project to attach to');
  final project = '${projects.first['id']}';

  final category = await t.step('listing category: create', () async {
    final made = await api.createCategory(name: '$marker category', description: 'made by a test', projectId: project, status: 'Published');
    t.undo('listing category', () => api.deleteCategory(made['id'] as Object));
    return made['id'] as Object;
  });
  if (category == null) return;
  await t.step('listing category: update', () async {
    await api.updateCategory(category, name: '$marker category 2', description: 'changed', projectId: project, status: 'Pending');
    final rows = await _pages((p) => api.fetchCategories(page: p));
    expect(rows.where((c) => '${c['id']}' == '$category').first['name'], '$marker category 2');
  });

  ListingSubmit form(String title, String price) => ListingSubmit(
        projectId: project, category: '$category', featureImage: _image, otherImages: const [], publishStatus: 'Pending', //
        label: 'Featured', videoUrl: '', title: title, hashTags: 'test', description: 'A test listing.', price: price,
        priceCurrency: 'USD', propertyType: 'House', propertyStatus: 'For Sale', bedrooms: '2', bathrooms: '1', squareFeet: '900',
        country: 'United Kingdom', city: 'London', features: 'Garden', address: '1 Test Street', contactName: 'Test',
        contactEmail: 'zz-desktop-test@example.com', contactPhone: '+440000000000',
      );
  final listing = await t.step('listing: create', () async {
    final made = await api.createProperty(form('$marker listing', '1000'));
    t.undo('listing', () => api.deleteProperty(made['id'] as Object));
    return made['id'] as Object;
  });
  if (listing != null) {
    Future<Map<String, dynamic>?> row() async =>
        (await _pages((p) async => (await api.fetchProperties(page: p)).rows)).where((p) => '${p['id']}' == '$listing').firstOrNull;
    await t.step('listing: update', () async {
      await api.updateProperty(listing, form('$marker listing 2', '1200'));
      final saved = await row();
      expect(saved?['title'], '$marker listing 2');
      expect(num.parse('${saved?['price']}'), 1200);
    });
    await t.step('listing: delete', () async {
      await api.deleteProperty(listing);
      t.undone('listing');
      expect(await row(), isNull);
    });
  }
  await t.step('listing category: delete', () async {
    await api.deleteCategory(category);
    t.undone('listing category');
    expect((await _pages((p) => api.fetchCategories(page: p))).where((c) => '${c['id']}' == '$category'), isEmpty);
  });
}
