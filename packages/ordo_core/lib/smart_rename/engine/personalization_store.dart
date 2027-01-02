import 'dart:convert';
import 'dart:io';

import 'sensitive_data_redactor.dart';

class PersonalizationRule {
  const PersonalizationRule({
    required this.id,
    required this.sourcePhrase,
    required this.preferredToken,
    required this.hitCount,
    required this.isPinned,
    required this.updatedAt,
  });

  final String id;
  final String sourcePhrase;
  final String preferredToken;
  final int hitCount;
  final bool isPinned;
  final DateTime updatedAt;

  PersonalizationRule copyWith({
    String? sourcePhrase,
    String? preferredToken,
    int? hitCount,
    bool? isPinned,
    DateTime? updatedAt,
  }) {
    return PersonalizationRule(
      id: id,
      sourcePhrase: sourcePhrase ?? this.sourcePhrase,
      preferredToken: preferredToken ?? this.preferredToken,
      hitCount: hitCount ?? this.hitCount,
      isPinned: isPinned ?? this.isPinned,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'sourcePhrase': sourcePhrase,
        'preferredToken': preferredToken,
        'hitCount': hitCount,
        'isPinned': isPinned,
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory PersonalizationRule.fromJson(Map<String, dynamic> json) {
    return PersonalizationRule(
      id: (json['id'] as String?) ??
          'rule_${DateTime.now().microsecondsSinceEpoch}',
      sourcePhrase: (json['sourcePhrase'] as String?) ?? '',
      preferredToken: (json['preferredToken'] as String?) ?? '',
      hitCount: (json['hitCount'] as num?)?.toInt() ?? 1,
      isPinned: (json['isPinned'] as bool?) ?? false,
      updatedAt: DateTime.tryParse((json['updatedAt'] as String?) ?? '') ??
          DateTime.now().toUtc(),
    );
  }
}

class PersonalizationCandidate {
  const PersonalizationCandidate({
    required this.sourcePhrase,
    required this.preferredToken,
    required this.hitCount,
  });

  final String sourcePhrase;
  final String preferredToken;
  final int hitCount;

  Map<String, dynamic> toJson() => {
        'sourcePhrase': sourcePhrase,
        'preferredToken': preferredToken,
        'hitCount': hitCount,
      };

  factory PersonalizationCandidate.fromJson(Map<String, dynamic> json) {
    return PersonalizationCandidate(
      sourcePhrase: (json['sourcePhrase'] as String?) ?? '',
      preferredToken: (json['preferredToken'] as String?) ?? '',
      hitCount: (json['hitCount'] as num?)?.toInt() ?? 1,
    );
  }
}

/// Privacy-safe local naming preference learner stored strictly on-device.
/// Promotes a phrase -> preferred token rule after >= 2 consistent user edits
/// or explicit user addition, while rejecting PII and personal-name patterns.
class PersonalizationStore {
  PersonalizationStore({
    this.enabled = true,
    List<PersonalizationRule>? rules,
    Map<String, PersonalizationCandidate>? candidates,
    SensitiveDataRedactor? redactor,
  })  : _rules = List<PersonalizationRule>.from(rules ?? const []),
        _candidates = Map<String, PersonalizationCandidate>.from(
          candidates ?? const {},
        ),
        _redactor = redactor ?? const SensitiveDataRedactor();

  static const int promotionThreshold = 2;

  bool enabled;
  final List<PersonalizationRule> _rules;
  final Map<String, PersonalizationCandidate> _candidates;
  final SensitiveDataRedactor _redactor;

  List<PersonalizationRule> get rules => List.unmodifiable(_rules);
  Map<String, PersonalizationCandidate> get candidates =>
      Map.unmodifiable(_candidates);

  /// Applies active user-learned substitutions cleanly to a list of tokens.
  List<String> applyToTokens(List<String> tokens) {
    if (!enabled || _rules.isEmpty || tokens.isEmpty) return tokens;

    var current = List<String>.from(tokens);
    // Apply longest multi-word rules before single-word substitutions.
    final ordered = List<PersonalizationRule>.from(_rules)
      ..sort(
        (a, b) => b.sourcePhrase
            .split(RegExp(r'\s+'))
            .length
            .compareTo(a.sourcePhrase.split(RegExp(r'\s+')).length),
      );

    for (final rule in ordered) {
      final srcWords = rule.sourcePhrase
          .trim()
          .split(RegExp(r'[\s_\-]+'))
          .where((w) => w.isNotEmpty)
          .map((w) => w.toLowerCase())
          .toList();
      final targetWords = rule.preferredToken
          .trim()
          .split(RegExp(r'[\s_\-]+'))
          .where((w) => w.isNotEmpty)
          .toList();
      if (srcWords.isEmpty || targetWords.isEmpty) continue;

      final next = <String>[];
      var i = 0;
      while (i < current.length) {
        var matched = false;
        if (i + srcWords.length <= current.length) {
          matched = true;
          for (var j = 0; j < srcWords.length; j++) {
            if (current[i + j].toLowerCase() != srcWords[j]) {
              matched = false;
              break;
            }
          }
        }
        if (matched) {
          next.addAll(targetWords);
          i += srcWords.length;
        } else {
          next.add(current[i]);
          i++;
        }
      }
      current = next;
    }
    return current;
  }

  /// Adds or updates a manual user preference rule (active immediately).
  bool addOrUpdateManualRule({
    required String sourcePhrase,
    required String preferredToken,
  }) {
    final cleanSrc = _normalizePhrase(sourcePhrase);
    final cleanDst = _normalizePreferred(preferredToken);
    if (!_isSafeSubstitution(cleanSrc, cleanDst)) return false;

    final idx = _rules.indexWhere(
      (r) => r.sourcePhrase.toLowerCase() == cleanSrc.toLowerCase(),
    );
    final now = DateTime.now().toUtc();
    if (idx >= 0) {
      _rules[idx] = _rules[idx].copyWith(
        sourcePhrase: cleanSrc,
        preferredToken: cleanDst,
        isPinned: true,
        updatedAt: now,
      );
    } else {
      _rules.add(
        PersonalizationRule(
          id: 'rule_${now.microsecondsSinceEpoch}',
          sourcePhrase: cleanSrc,
          preferredToken: cleanDst,
          hitCount: promotionThreshold,
          isPinned: true,
          updatedAt: now,
        ),
      );
    }
    return true;
  }

  bool updateRuleById({
    required String id,
    required String sourcePhrase,
    required String preferredToken,
  }) {
    final cleanSrc = _normalizePhrase(sourcePhrase);
    final cleanDst = _normalizePreferred(preferredToken);
    if (!_isSafeSubstitution(cleanSrc, cleanDst)) return false;

    final idx = _rules.indexWhere((r) => r.id == id);
    if (idx < 0) return false;
    _rules[idx] = _rules[idx].copyWith(
      sourcePhrase: cleanSrc,
      preferredToken: cleanDst,
      updatedAt: DateTime.now().toUtc(),
    );
    return true;
  }

  void removeRuleById(String id) {
    _rules.removeWhere((r) => r.id == id);
  }

  void clearAll() {
    _rules.clear();
    _candidates.clear();
  }

  /// Records a confirmed user edit from [suggestedBaseName] -> [userChosenBaseName]
  /// and learns safe reusable terminology substitutions after >= 2 consistent hits.
  /// Returns true if state changed.
  bool recordConfirmedEdit({
    required String suggestedBaseName,
    required String userChosenBaseName,
  }) {
    if (!enabled) return false;
    final sugTokens = suggestedBaseName
        .split(RegExp(r'[\s_\-]+'))
        .where((t) => t.isNotEmpty)
        .toList();
    final usrTokens = userChosenBaseName
        .split(RegExp(r'[\s_\-]+'))
        .where((t) => t.isNotEmpty)
        .toList();
    if (sugTokens.isEmpty || usrTokens.isEmpty) return false;

    // 1. Check multi-word abbreviation in-place (e.g., Operating Systems -> OS,
    //    Database Management Systems -> DBMS).
    var changed = false;
    var prefix = 0;
    while (prefix < sugTokens.length &&
        prefix < usrTokens.length &&
        sugTokens[prefix].toLowerCase() == usrTokens[prefix].toLowerCase()) {
      prefix++;
    }
    var sugEnd = sugTokens.length - 1;
    var usrEnd = usrTokens.length - 1;
    while (sugEnd >= prefix &&
        usrEnd >= prefix &&
        sugTokens[sugEnd].toLowerCase() == usrTokens[usrEnd].toLowerCase()) {
      sugEnd--;
      usrEnd--;
    }

    if (sugEnd >= prefix && usrEnd >= prefix) {
      final diffSrc = sugTokens.sublist(prefix, sugEnd + 1).join(' ');
      final diffDst = usrTokens.sublist(prefix, usrEnd + 1).join('_');
      if (sugTokens.sublist(prefix, sugEnd + 1).length <= 4 &&
          usrTokens.sublist(prefix, usrEnd + 1).length <= 3) {
        changed = _recordPairObservation(diffSrc, diffDst) || changed;
      }
    }
    return changed;
  }

  bool _recordPairObservation(String sourcePhrase, String preferredToken) {
    final cleanSrc = _normalizePhrase(sourcePhrase);
    final cleanDst = _normalizePreferred(preferredToken);
    if (!_isSafeSubstitution(cleanSrc, cleanDst)) return false;

    final existingIdx = _rules.indexWhere(
      (r) => r.sourcePhrase.toLowerCase() == cleanSrc.toLowerCase(),
    );
    if (existingIdx >= 0) {
      final current = _rules[existingIdx];
      if (!current.isPinned &&
          current.preferredToken.toLowerCase() != cleanDst.toLowerCase()) {
        _rules[existingIdx] = current.copyWith(
          preferredToken: cleanDst,
          hitCount: current.hitCount + 1,
          updatedAt: DateTime.now().toUtc(),
        );
        return true;
      }
      _rules[existingIdx] = current.copyWith(
        hitCount: current.hitCount + 1,
        updatedAt: DateTime.now().toUtc(),
      );
      return true;
    }

    final candKey = '${cleanSrc.toLowerCase()}=>${cleanDst.toLowerCase()}';
    final prev = _candidates[candKey];
    final nextCount = (prev?.hitCount ?? 0) + 1;

    if (nextCount >= promotionThreshold) {
      _candidates.remove(candKey);
      final now = DateTime.now().toUtc();
      _rules.add(
        PersonalizationRule(
          id: 'learned_${now.microsecondsSinceEpoch}',
          sourcePhrase: cleanSrc,
          preferredToken: cleanDst,
          hitCount: nextCount,
          isPinned: false,
          updatedAt: now,
        ),
      );
    } else {
      _candidates[candKey] = PersonalizationCandidate(
        sourcePhrase: cleanSrc,
        preferredToken: cleanDst,
        hitCount: nextCount,
      );
    }
    return true;
  }

  bool _isSafeSubstitution(String sourcePhrase, String preferredToken) {
    if (sourcePhrase.length < 2 || preferredToken.length < 2) return false;
    if (sourcePhrase.toLowerCase() == preferredToken.toLowerCase()) return false;
    if (_redactor.containsSensitiveToken(sourcePhrase) ||
        _redactor.containsSensitiveToken(preferredToken)) {
      return false;
    }
    // Reject pure numbers, dates, or file extensions.
    if (RegExp(r'^[\d\.\-_]+$').hasMatch(sourcePhrase) ||
        RegExp(r'^[\d\.\-_]+$').hasMatch(preferredToken)) {
      return false;
    }
    // Reject rules that look like personal-name labels.
    if (RegExp(r'\b(?:name|roll|id|email|phone|otp|aadhaar|pan|ssn)\b',
            caseSensitive: false)
        .hasMatch(sourcePhrase)) {
      return false;
    }
    return true;
  }

  String _normalizePhrase(String raw) =>
      raw.replaceAll(RegExp(r'[\s_]+'), ' ').trim();

  String _normalizePreferred(String raw) => raw
      .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F\x7F]+'), ' ')
      .trim()
      .replaceAll(RegExp(r'\s+'), '_');

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'rules': _rules.map((r) => r.toJson()).toList(),
        'candidates': {
          for (final e in _candidates.entries) e.key: e.value.toJson(),
        },
      };

  static PersonalizationStore fromJsonString(String raw) {
    final map = jsonDecode(raw) as Map<String, dynamic>;
    final enabled = (map['enabled'] as bool?) ?? true;
    final rawRules = map['rules'] as List<dynamic>? ?? const [];
    final rules = rawRules
        .whereType<Map<String, dynamic>>()
        .map(PersonalizationRule.fromJson)
        .toList();
    final rawCandidates = map['candidates'] as Map<String, dynamic>? ?? const {};
    final candidates = <String, PersonalizationCandidate>{};
    for (final entry in rawCandidates.entries) {
      if (entry.value is Map<String, dynamic>) {
        candidates[entry.key] = PersonalizationCandidate.fromJson(
          entry.value as Map<String, dynamic>,
        );
      }
    }
    return PersonalizationStore(
      enabled: enabled,
      rules: rules,
      candidates: candidates,
    );
  }

  static Future<PersonalizationStore> loadFromFile(String filePath) async {
    final file = File(filePath);
    if (!await file.exists()) {
      return PersonalizationStore();
    }
    try {
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return PersonalizationStore();
      return PersonalizationStore.fromJsonString(raw);
    } catch (_) {
      return PersonalizationStore();
    }
  }

  Future<void> saveToFile(String filePath) async {
    final file = File(filePath);
    await file.parent.create(recursive: true);
    await file.writeAsString(jsonEncode(toJson()), flush: true);
  }
}
