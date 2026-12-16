/// Lightweight offline language detector for selecting the matching TTS voice
/// and language code when speaking assistant responses.
class SpeechLanguageDetector {
  const SpeechLanguageDetector._();

  /// Returns an ISO-639-1 language prefix (`en`, `fr`, `es`, `de`, `ar`, `zh`,
  /// `ja`, `ko`, `ru`, `pt`, `it`) detected from [text], defaulting to `'en'`.
  static String detectLanguageCode(String text) {
    final s = text.trim();
    if (s.isEmpty) return 'en';

    // Non-Latin scripts (high-confidence Unicode range checks)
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
      } else if ((r >= 0x3040 && r <= 0x30FF)) {
        kana++;
      } else if (r >= 0xAC00 && r <= 0xD7AF) {
        hangul++;
      } else if (r >= 0x4E00 && r <= 0x9FFF) {
        cjk++;
      }
    }
    if (arabic >= 3) return 'ar';
    if (kana >= 2) return 'ja';
    if (hangul >= 2) return 'ko';
    if (cjk >= 2) return 'zh';
    if (cyrillic >= 3) return 'ru';

    // Latin-script language scoring using common stop-words & diacritics
    final lower = s.toLowerCase();
    final words = lower
        .split(RegExp(r'[^a-zàâäéèêëîïôöùûüçñáíóúüß]+'))
        .where((w) => w.isNotEmpty)
        .toList();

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

    // Diacritic tie-breakers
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
    return bestLang;
  }

  /// Converts a 2-letter language code into a standard BCP-47 locale tag.
  static String defaultLocaleFor(String langCode) => switch (langCode) {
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
