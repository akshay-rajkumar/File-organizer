class AiSuggestion {
  const AiSuggestion({
    required this.category,
    this.suggestedFilename,
    required this.confidence,
  });

  final String category;
  final String? suggestedFilename;
  final double confidence;

  Map<String, dynamic> toJson() => {
        'category': category,
        'suggestedFilename': suggestedFilename,
        'confidence': confidence,
      };

  factory AiSuggestion.fromJson(Map<String, dynamic> json) {
    return AiSuggestion(
      category: (json['category'] as String?) ?? 'Others',
      suggestedFilename: json['suggestedFilename'] as String?,
      confidence: ((json['confidence'] as num?) ?? 0.0).toDouble().clamp(0.0, 1.0),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AiSuggestion &&
          other.category == category &&
          other.suggestedFilename == suggestedFilename &&
          other.confidence == confidence);

  @override
  int get hashCode => Object.hash(category, suggestedFilename, confidence);
}
