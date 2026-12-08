import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../auth/data/app_user.dart';
import '../../gallery/gallery_api.dart' show mimeOf;

/// updateProfile in the web AuthContext.js.
///
///   PUT  /profile-update/{id}  JSON {name, username, phone, city, country,
///        about_me, skills, sendername, senderemail}       → { message }
///   POST /profile-update/{id}  multipart, `_method=PUT`, `profile_pic` plus
///        the same fields (each falling back to the current user's value so
///        nothing gets wiped)                               → { message }
class ProfileApi {
  ProfileApi(this._api);

  final ApiClient _api;

  /// The profile form's keys, in the order the web sends them.
  static const fields = [
    'name',
    'username',
    'phone',
    'city',
    'country',
    'about_me',
    'skills',
    'sendername',
    'senderemail',
  ];

  /// Saves [form] (and, when given, the photo at [image]). Returns the
  /// backend's message; throws [ApiException] with its words on failure.
  Future<String> updateProfile(AppUser? user, Map<String, String> form, {PickedPhoto? image}) async {
    if (user?.id == null) throw ApiException('User ID not found. Please log in again.'.tr);
    final path = '/profile-update/${user!.id}';
    final fallback = 'Failed to update profile'.tr;
    Object? result;
    if (image == null) {
      result = await _api.put(path, body: {for (final k in fields) k: (form[k] ?? '').trim()}, fallback: fallback);
    } else {
      final mime = mimeOf(image.name);
      final data = FormData.fromMap({
        '_method': 'PUT',
        'profile_pic': await MultipartFile.fromFile(image.path,
            filename: image.name, contentType: mime.isEmpty ? null : DioMediaType.parse(mime)),
        for (final k in fields) k: _orUser(form[k], user.raw[k] ?? (k == 'name' ? user.name : null)),
      });
      try {
        result = (await _api.dio.post(path, data: data)).data;
      } on DioException catch (e) {
        throw ApiException.fromDio(e, fallback: fallback);
      }
    }
    final message = result is Map ? result['message'] : null;
    return message is String && message.isNotEmpty ? message : 'Profile updated successfully'.tr;
  }

  /// `profileData.x?.trim() || user.x || ''`.
  static String _orUser(String? value, Object? userValue) {
    final v = (value ?? '').trim();
    if (v.isNotEmpty) return v;
    final u = userValue == null || userValue == false ? '' : '$userValue';
    return u;
  }
}

final profileApiProvider = Provider<ProfileApi>((ref) => ProfileApi(ref.watch(apiClientProvider)));

/// A photo chosen for upload.
class PickedPhoto {
  const PickedPhoto({required this.path, required this.name, required this.size});

  final String path;
  final String name;
  final int size;
}

/// The hidden `<input type="file" accept="image/*">` of ProfileAvatar: opens
/// the system picker; null when cancelled. Overridable in tests.
final profilePhotoPickerProvider = Provider<Future<PickedPhoto?> Function()>((ref) => () async {
      final file = await FilePicker.pickFile(type: FileType.image);
      final path = file?.path;
      if (file == null || path == null) return null;
      return PickedPhoto(path: path, name: file.name, size: await file.length());
    });
