import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:ordo_core/ordo_core.dart';

/// OS-keyring-backed [SecretStorePort] using `flutter_secure_storage`.
/// Keys are stored under `ordo_api_key_<provider.name>` (with fallback read
/// from legacy `tidyflow_api_key_<provider.name>`) and never written to
/// `rules.yaml`.
class FlutterSecretStore implements SecretStorePort {
  FlutterSecretStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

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
          'System keyring unavailable (${e.message ?? e.code}). Unlock keyring or use CLI env vars.';
      return null;
    } catch (_) {
      _lastWarning =
          'System keyring could not be read. Check that your secret service is unlocked.';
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
          'Could not save key to system keyring (${e.message ?? e.code}). Unlock your Linux keyring.';
      throw SecretStoreException(_lastWarning!, cause: e);
    } catch (e) {
      _lastWarning =
          'Could not access system keyring. Unlock your Linux keyring before saving API keys.';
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
          'Could not clear key from system keyring (${e.message ?? e.code}).';
      throw SecretStoreException(_lastWarning!, cause: e);
    } catch (e) {
      _lastWarning = 'Could not clear key from system keyring.';
      throw SecretStoreException(_lastWarning!, cause: e);
    }
  }
}
