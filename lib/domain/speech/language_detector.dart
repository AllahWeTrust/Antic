/// Lightweight offline language & dialect detector for adaptive multilingual
/// speech routing (STT engine selection, TTS voice/engine selection, and
/// post-transcription context correction).
///
/// Supports major global languages plus specialized dialect detection (such as
/// Moroccan Darija `ar-MA` / `ary` in both Arabic script and Latin Arabizi)
/// without restricting any other language.
class DetectedSpeechLocale {
  const DetectedSpeechLocale({
    required this.languageCode,
    this.dialectCode = '',
    required this.localeTag,
    required this.label,
    this.confidence = 0.8,
  });

  /// ISO-639-1 language code (`en`, `fr`, `ar`, `es`, `de`, `zh`, etc.).
  final String languageCode;

  /// Optional dialect/region tag (`ar-MA` / `ary` for Moroccan Darija, `ar-EG`, etc.).
  final String dialectCode;

  /// Standard BCP-47 locale tag (`en-US`, `fr-FR`, `ar-MA`, `ar-SA`, etc.).
  final String localeTag;

  /// Human-readable display label (`Moroccan Darija`, `French`, `English`, etc.).
  final String label;

  final double confidence;

  bool get isMoroccanDarija =>
      dialectCode.toLowerCase() == 'ar-ma' ||
      dialectCode.toLowerCase() == 'ary' ||
      localeTag.toLowerCase() == 'ar-ma';
}

class SpeechLanguageDetector {
  const SpeechLanguageDetector._();

  // Moroccan Darija lexical markers in Arabic script (high-precision).
  static const _darijaArabicMarkers = <String>{
    'واش', 'بزاف', 'مزيان', 'مزيانة', 'عافاك', 'ديال', 'ديالي', 'ديالك',
    'شنو', 'أشنو', 'فين', 'بغيت', 'بغيتي', 'كاين', 'كاينة', 'ماكاينش',
    'دابا', 'لاباس', 'غادي', 'غادة', 'كيفاش', 'علاش', 'هانية', 'صافي',
    'شحال', 'خدام', 'خدامة', 'مغربي', 'الدارجة', 'بصح', 'واخا', 'تبارك',
    'مليح', 'زوين', 'زوينة', 'حيت', 'باش', 'عندك', 'معاك', 'شوية',
  };

  // Moroccan Darija lexical markers in Latin Arabizi (common in voice/chat).
  static const _darijaLatinMarkers = <String>{
    'wach', 'wash', 'labas', 'bzzaf', 'bzaf', 'mezian', 'mzyan', 'meziane',
    '3afak', 'afak', 'dyal', 'dial', 'dyali', 'chno', 'shno', 'achno',
    'bghit', 'bghiti', 'kayn', 'kayna', 'makaynch', 'daba', 'kifach',
    'kifash', '3lach', 'alach', 'hanya', 'zwina', 'zwin', 'safi', 'chhal',
    'shhal', 'wakha', 'bessah', 'bsah', 'khdam', 'darija', 'ghadi', 'chwiya',
    'shwiya', 'm3ak', '3andek', 'bach', 'hit', 'salam',
  };

  // Egyptian Arabic lexical markers for non-restrictive dialect awareness.
  static const _egyptianArabicMarkers = <String>{
    'ازيك', 'إزيك', 'عامل ايه', 'عايز', 'عايزة', 'كده', 'بتاع', 'علشان',
    'مش', 'ايه', 'فينك', 'دلوقتي', 'يعني',
  };

  /// Detects language AND dialect from [text] cleanly and instantaneously
  /// without invoking an LLM. When [text] is empty or ambiguous, honors
  /// optional [languageHint] (e.g. `ar-MA`, `ary`, `fr-FR`, `en`).
  static DetectedSpeechLocale detect(String text, {String? languageHint}) {
    final s = text.trim();
    final hint = (languageHint ?? '').trim().toLowerCase();
    if (s.isEmpty) {
      if (hint == 'ar-ma' || hint == 'ary' || hint.contains('darija')) {
        return const DetectedSpeechLocale(
          languageCode: 'ar',
          dialectCode: 'ar-MA',
          localeTag: 'ar-MA',
          label: 'Moroccan Darija (ar-MA)',
          confidence: 0.75,
        );
      }
      if (hint.isNotEmpty && hint != 'auto') {
        final lang = hint.split(RegExp(r'[-_]')).first;
        return DetectedSpeechLocale(
          languageCode: lang,
          dialectCode: hint.contains('-') ? hint : '',
          localeTag: hint.contains('-') ? hint : lang,
          label: lang.toUpperCase(),
          confidence: 0.7,
        );
      }
      return const DetectedSpeechLocale(
        languageCode: 'en',
        localeTag: 'en-US',
        label: 'English',
        confidence: 0.5,
      );
    }

    // 1. Non-Latin script detection
    var arabic = 0;
    var cyrillic = 0;
    var cjk = 0;
    var kana = 0;
    var hangul = 0;
    for (final r in s.runes) {
      if (r >= 0x0600 && r <= 0x06FF) {
        arabic++;
      } else if (r >= 0x0400 && r <= 0x04FF) {
        cyrillic++;
      } else if (r >= 0x3040 && r <= 0x30FF) {
        kana++;
      } else if (r >= 0xAC00 && r <= 0xD7AF) {
        hangul++;
      } else if (r >= 0x4E00 && r <= 0x9FFF) {
        cjk++;
      }
    }

    if (arabic >= 2) {
      final arWords = s
          .split(RegExp(r'[\s،؛؟.,!?()"\-]+'))
          .map((w) => w.trim())
          .where((w) => w.isNotEmpty)
          .toList();
      var darijaHits = 0;
      var egyptianHits = 0;
      for (final w in arWords) {
        if (_darijaArabicMarkers.contains(w)) darijaHits++;
        if (_egyptianArabicMarkers.contains(w)) egyptianHits++;
      }
      if (darijaHits >= 1) {
        return DetectedSpeechLocale(
          languageCode: 'ar',
          dialectCode: 'ar-MA',
          localeTag: 'ar-MA',
          label: 'Moroccan Darija (ar-MA)',
          confidence: darijaHits >= 2 ? 0.94 : 0.84,
        );
      }
      if (egyptianHits >= 2) {
        return const DetectedSpeechLocale(
          languageCode: 'ar',
          dialectCode: 'ar-EG',
          localeTag: 'ar-EG',
          label: 'Egyptian Arabic (ar-EG)',
          confidence: 0.86,
        );
      }
      return const DetectedSpeechLocale(
        languageCode: 'ar',
        dialectCode: 'ar-SA',
        localeTag: 'ar-SA',
        label: 'Arabic',
        confidence: 0.92,
      );
    }
    if (kana >= 2) {
      return const DetectedSpeechLocale(
        languageCode: 'ja',
        localeTag: 'ja-JP',
        label: 'Japanese',
        confidence: 0.95,
      );
    }
    if (hangul >= 2) {
      return const DetectedSpeechLocale(
        languageCode: 'ko',
        localeTag: 'ko-KR',
        label: 'Korean',
        confidence: 0.95,
      );
    }
    if (cjk >= 2) {
      return const DetectedSpeechLocale(
        languageCode: 'zh',
        localeTag: 'zh-CN',
        label: 'Chinese',
        confidence: 0.93,
      );
    }
    if (cyrillic >= 3) {
      return const DetectedSpeechLocale(
        languageCode: 'ru',
        localeTag: 'ru-RU',
        label: 'Russian',
        confidence: 0.93,
      );
    }

    // 2. Latin-script language & Arabizi Darija detection
    final lower = s.toLowerCase();
    final words = lower
        .split(RegExp(r'[^a-z0-9àâäéèêëîïôöùûüçñáíóúüß]+'))
        .where((w) => w.isNotEmpty)
        .toList();

    var darijaLatinHits = 0;
    for (final w in words) {
      if (_darijaLatinMarkers.contains(w)) darijaLatinHits++;
    }
    // High-confidence Moroccan Darija Arabizi (e.g. "wach labas", "bghit n3raf", "chno kayn")
    if (darijaLatinHits >= 2 ||
        (darijaLatinHits == 1 &&
            words.length <= 4 &&
            words.any(
              (w) =>
                  w == 'wach' ||
                  w == 'labas' ||
                  w == 'bzzaf' ||
                  w == '3afak' ||
                  w == 'chno' ||
                  w == 'kifach' ||
                  w == 'bghit' ||
                  w == 'darija',
            ))) {
      return DetectedSpeechLocale(
        languageCode: 'ar',
        dialectCode: 'ar-MA',
        localeTag: 'ar-MA',
        label: 'Moroccan Darija (ar-MA)',
        confidence: darijaLatinHits >= 2 ? 0.90 : 0.78,
      );
    }

    final scores = <String, int>{
      'en': 0,
      'fr': 0,
      'es': 0,
      'de': 0,
      'it': 0,
      'pt': 0,
    };

    const enWords = {
      'the', 'is', 'are', 'and', 'you', 'that', 'have', 'for', 'with',
      'this', 'from', 'hello', 'what', 'can', 'not', 'your', 'will', 'how',
    };
    const frWords = {
      'le', 'la', 'les', 'des', 'est', 'sont', 'et', 'vous', 'nous', 'pour',
      'dans', 'avec', 'que', 'qui', 'une', 'bonjour', 'merci', 'pas', 'sur',
      'mais', 'tout', 'cette', 'comme', 'je', 'tu', 'il', 'elle',
    };
    const esWords = {
      'el', 'la', 'los', 'las', 'es', 'son', 'y', 'que', 'para', 'con',
      'una', 'hola', 'gracias', 'por', 'como', 'pero', 'esto', 'muy', 'del',
      'más', 'está', 'están', 'puede', 'todo',
    };
    const deWords = {
      'der', 'die', 'das', 'und', 'ist', 'sind', 'nicht', 'mit', 'für',
      'ein', 'eine', 'ich', 'sie', 'wir', 'hallo', 'danke', 'auf', 'wie',
    };
    const itWords = {
      'il', 'lo', 'gli', 'che', 'non', 'per', 'con', 'una', 'ciao', 'grazie',
      'sono', 'come', 'della', 'questo', 'anche',
    };
    const ptWords = {
      'não', 'para', 'com', 'uma', 'olá', 'obrigado', 'você', 'como', 'mais',
      'isso', 'está', 'são', 'pelo', 'dos', 'das',
    };

    for (final w in words) {
      if (enWords.contains(w)) scores['en'] = scores['en']! + 2;
      if (frWords.contains(w)) scores['fr'] = scores['fr']! + 2;
      if (esWords.contains(w)) scores['es'] = scores['es']! + 2;
      if (deWords.contains(w)) scores['de'] = scores['de']! + 2;
      if (itWords.contains(w)) scores['it'] = scores['it']! + 2;
      if (ptWords.contains(w)) scores['pt'] = scores['pt']! + 2;
    }

    if (lower.contains('ç') || lower.contains('ê') || lower.contains('è')) {
      scores['fr'] = scores['fr']! + 2;
    }
    if (lower.contains('ñ') || lower.contains('¿') || lower.contains('¡')) {
      scores['es'] = scores['es']! + 3;
    }
    if (lower.contains('ß') || lower.contains('ä') || lower.contains('ö')) {
      scores['de'] = scores['de']! + 3;
    }
    if (lower.contains('ã') || lower.contains('õ')) {
      scores['pt'] = scores['pt']! + 3;
    }

    var bestLang = 'en';
    var bestScore = scores['en']!;
    scores.forEach((lang, sc) {
      if (sc > bestScore) {
        bestScore = sc;
        bestLang = lang;
      }
    });

    return DetectedSpeechLocale(
      languageCode: bestLang,
      localeTag: defaultLocaleFor(bestLang),
      label: languageLabel(bestLang),
      confidence: bestScore >= 4 ? 0.90 : (bestScore >= 2 ? 0.78 : 0.60),
    );
  }

  /// Returns an ISO-639-1 language prefix (`en`, `fr`, `es`, `de`, `ar`, `zh`,
  /// `ja`, `ko`, `ru`, `pt`, `it`) detected from [text], defaulting to `'en'`.
  static String detectLanguageCode(String text) => detect(text).languageCode;

  /// Converts a 2-letter language code (or dialect code like `ar-MA`) into a
  /// standard BCP-47 locale tag.
  static String defaultLocaleFor(String langCode) {
    final norm = langCode.trim().toLowerCase();
    if (norm == 'ar-ma' || norm == 'ary') return 'ar-MA';
    if (norm == 'ar-eg') return 'ar-EG';
    return switch (norm.split('-').first) {
      'fr' => 'fr-FR',
      'es' => 'es-ES',
      'de' => 'de-DE',
      'it' => 'it-IT',
      'pt' => 'pt-BR',
      'ar' => 'ar-SA',
      'ru' => 'ru-RU',
      'zh' => 'zh-CN',
      'ja' => 'ja-JP',
      'ko' => 'ko-KR',
      _ => 'en-US',
    };
  }

  static String languageLabel(String langCode) {
    final norm = langCode.trim().toLowerCase();
    if (norm == 'ar-ma' || norm == 'ary') return 'Moroccan Darija (ar-MA)';
    return switch (norm.split('-').first) {
      'fr' => 'French',
      'es' => 'Spanish',
      'de' => 'German',
      'it' => 'Italian',
      'pt' => 'Portuguese',
      'ar' => 'Arabic',
      'ru' => 'Russian',
      'zh' => 'Chinese',
      'ja' => 'Japanese',
      'ko' => 'Korean',
      _ => 'English',
    };
  }
}
