enum AiLanguage {
  english,
  urdu,
  romanUrdu;

  String toJson() => name;

  static AiLanguage fromJson(Object? json) {
    final name = (json ?? '').toString();
    for (final value in values) {
      if (value.name == name) return value;
    }
    return AiLanguage.english;
  }
}
