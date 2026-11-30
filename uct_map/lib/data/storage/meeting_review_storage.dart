import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class MeetingReviewStorage {
  const MeetingReviewStorage();

  static const _storage = FlutterSecureStorage();

  String _key(String userId) =>
      'uct.meeting-review.${Uri.encodeComponent(userId)}';

  Future<Set<String>> read(String userId) async {
    final value = await _storage.read(key: _key(userId));
    return value == null
        ? {}
        : (jsonDecode(value) as List).whereType<String>().toSet();
  }

  Future<void> save(String userId, Set<String> reviewed) =>
      _storage.write(key: _key(userId), value: jsonEncode(reviewed.toList()));
}
