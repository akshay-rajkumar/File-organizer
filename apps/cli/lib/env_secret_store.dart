import 'dart:io';

import 'package:ordo_core/ordo_core.dart';

/// CLI [SecretStorePort] backed by process environment variables:
/// `ORDO_API_KEY` (with legacy `TIDYFLOW_API_KEY` fallback) or provider-specific
/// `GEMINI_API_KEY`, `OPENAI_API_KEY`, `GROQ_API_KEY`, and `OPENROUTER_API_KEY`.
class EnvSecretStore implements SecretStorePort {
  EnvSecretStore({Map<String, String>? environment})
      : _environment = environment ?? Platform.environment;

  final Map<String, String> _environment;

  static String? envVarForProvider(AiProvider provider) {
    return switch (provider) {
      AiProvider.ollama => null,
      AiProvider.gemini => 'GEMINI_API_KEY',
      AiProvider.openai => 'OPENAI_API_KEY',
      AiProvider.groq => 'GROQ_API_KEY',
      AiProvider.openrouter => 'OPENROUTER_API_KEY',
      AiProvider.custom => 'ORDO_API_KEY',
    };
  }

  @override
  Future<String?> readApiKey(AiProvider provider) async {
    if (!provider.requiresApiKey) return null;

    final generic = _environment['ORDO_API_KEY']?.trim();
    if (generic != null && generic.isNotEmpty) {
      return generic;
    }

    final legacyGeneric = _environment['TIDYFLOW_API_KEY']?.trim();
    if (legacyGeneric != null && legacyGeneric.isNotEmpty) {
      return legacyGeneric;
    }

    final specificName = envVarForProvider(provider);
    if (specificName != null) {
      final specific = _environment[specificName]?.trim();
      if (specific != null && specific.isNotEmpty) {
        return specific;
      }
    }
    return null;
  }

  @override
  Future<void> writeApiKey(AiProvider provider, String apiKey) async {
    throw const SecretStoreException(
      'CLI reads API keys from environment variables (ORDO_API_KEY, GEMINI_API_KEY, OPENAI_API_KEY, GROQ_API_KEY, OPENROUTER_API_KEY).',
    );
  }

  @override
  Future<void> deleteApiKey(AiProvider provider) async {
    throw const SecretStoreException(
      'CLI cannot unset parent shell environment variables.',
    );
  }
}
