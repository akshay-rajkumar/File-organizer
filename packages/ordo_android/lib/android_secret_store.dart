import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:ordo_core/ordo_core.dart';

/// Android KeyStore-backed [SecretStorePort] built on `flutter_secure_storage`.
/// Keys are stored under `ordo_api_key_<provider.name>` (with fallback read
/// from legacy `tidyflow_api_key_<provider.name>`) and never written to
/// `rules.yaml`, `SharedPreferences`, or logs.
class AndroidSecretStore implements SecretStorePort {
  AndroidSecretStore({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(
                resetOnError: true,
                migrateWithBackup: false,
              ),
            );

  final FlutterSecureStorage _storage;

  String? _lastWarning;
  String? get lastWarning => _lastWarning;

  static String storageKeyFor(AiProvider provider) =>
      'ordo_api_key_${provider.name}';

  static String _legacyStorageKeyFor(AiProvider provider) =>
      'tidyflow_api_key_${provider.name}';

  @override
  Future<String?> readApiKey(AiProvider provider) async {
    if (!provider.requiresApiKey) {
      _lastWarning = null;
      return null;
    }
    try {
      var raw = await _storage.read(key: storageKeyFor(provider));
      if (raw == null || raw.trim().isEmpty) {
        raw = await _storage.read(key: _legacyStorageKeyFor(provider));
      }
      _lastWarning = null;
      final trimmed = raw?.trim();
      return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
    } on PlatformException catch (e) {
      _lastWarning =
          'Android KeyStore unavailable (${e.message ?? e.code}). Please re-enter your key if needed.';
      return null;
    } catch (_) {
      _lastWarning = 'Could not read key from Android KeyStore.';
      return null;
    }
  }

  @override
  Future<void> writeApiKey(AiProvider provider, String apiKey) async {
    if (!provider.requiresApiKey) return;
    final trimmed = apiKey.trim();
    try {
      if (trimmed.isEmpty) {
        await _storage.delete(key: storageKeyFor(provider));
        await _storage.delete(key: _legacyStorageKeyFor(provider));
      } else {
        await _storage.write(
          key: storageKeyFor(provider),
          value: trimmed,
        );
        await _storage.delete(key: _legacyStorageKeyFor(provider));
      }
      _lastWarning = null;
    } on PlatformException catch (e) {
      _lastWarning =
          'Could not save key to Android KeyStore (${e.message ?? e.code}).';
      throw SecretStoreException(_lastWarning!, cause: e);
    } catch (e) {
      _lastWarning = 'Could not write key to Android KeyStore.';
      throw SecretStoreException(_lastWarning!, cause: e);
    }
  }

  @override
  Future<void> deleteApiKey(AiProvider provider) async {
    try {
      await _storage.delete(key: storageKeyFor(provider));
      await _storage.delete(key: _legacyStorageKeyFor(provider));
      _lastWarning = null;
    } on PlatformException catch (e) {
      _lastWarning =
          'Could not remove key from Android KeyStore (${e.message ?? e.code}).';
      throw SecretStoreException(_lastWarning!, cause: e);
    } catch (e) {
      _lastWarning = 'Could not remove key from Android KeyStore.';
      throw SecretStoreException(_lastWarning!, cause: e);
    }
  }
}
