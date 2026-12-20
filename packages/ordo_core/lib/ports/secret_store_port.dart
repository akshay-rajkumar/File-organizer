import '../models/rule_config.dart';

/// OS-agnostic abstraction for storing sensitive AI provider API keys outside
/// plain-text YAML/JSON configuration files.
abstract class SecretStorePort {
  Future<String?> readApiKey(AiProvider provider);
  Future<void> writeApiKey(AiProvider provider, String apiKey);
  Future<void> deleteApiKey(AiProvider provider);
}

/// Typed exception surfaced when an OS keyring/secret backend cannot be
/// accessed (for example on headless Linux without an unlocked keyring).
class SecretStoreException implements Exception {
  const SecretStoreException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() => 'SecretStoreException: $message';
}

/// Ephemeral in-memory implementation useful for tests or fallback operation.
class InMemorySecretStore implements SecretStorePort {
  final Map<AiProvider, String> _keys = {};

  @override
  Future<String?> readApiKey(AiProvider provider) async {
    final value = _keys[provider]?.trim();
    return (value == null || value.isEmpty) ? null : value;
  }

  @override
  Future<void> writeApiKey(AiProvider provider, String apiKey) async {
    final trimmed = apiKey.trim();
    if (trimmed.isEmpty) {
      _keys.remove(provider);
    } else {
      _keys[provider] = trimmed;
    }
  }

  @override
  Future<void> deleteApiKey(AiProvider provider) async {
    _keys.remove(provider);
  }
}
