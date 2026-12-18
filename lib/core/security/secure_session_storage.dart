import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SecureSessionStorage extends LocalStorage {
  final String sessionKey;

  const SecureSessionStorage({required this.sessionKey});

  static const _storage = FlutterSecureStorage();

  @override
  Future<void> initialize() async {
    await _storage.containsKey(key: sessionKey);
  }

  @override
  Future<bool> hasAccessToken() {
    return _storage.containsKey(key: sessionKey);
  }

  @override
  Future<String?> accessToken() {
    return _storage.read(key: sessionKey);
  }

  @override
  Future<void> persistSession(String persistSessionString) {
    return _storage.write(key: sessionKey, value: persistSessionString);
  }

  @override
  Future<void> removePersistedSession() {
    return _storage.delete(key: sessionKey);
  }
}
