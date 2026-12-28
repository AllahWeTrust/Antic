import 'dart:convert';

import '../../domain/model/interaction_contract.dart';
import '../../domain/model/model_entities.dart';
import '../../domain/speech/language_detector.dart';
import '../../infrastructure/model/model_provider_gateway.dart';

/// Result of post-transcription analysis & optional AI correction.
class PostTranscriptionCorrectionResult {
  const PostTranscriptionCorrectionResult({
    required this.originalText,
    required this.correctedText,
    required this.wasCorrected,
    required this.uncertain,
    required this.usedLlm,
    this.reason = '',
  });

  /// Exact raw transcript produced by the STT engine (always preserved).
  final String originalText;

  /// Final cleaned transcript (equals [originalText] if unchanged).
  final String correctedText;

  final bool wasCorrected;

  /// True if the transcription still appears uncertain/garbled and should be
  /// retried once with a fallback STT engine when audio bytes are available.
  final bool uncertain;

  final bool usedLlm;
  final String reason;
}

/// Efficient post-transcription AI corrector (Requirement 11).
///
/// Design invariants:
/// - NEVER runs per interim audio segment — ONLY runs once after the user
///   finishes speaking.
/// - Runs a zero-cost local uncertainty & coherence gate first; skips the LLM
///   completely when the STT result is clean and high-confidence.
/// - When invoked, makes ONE lightweight LLM call (`temperature: 0.0`,
///   `maxTokens: 180`) using linguistic context, detected language/dialect
///   (e.g. Moroccan Darija `ar-MA`), and recent conversation context.
/// - ALWAYS preserves `originalText` and rejects hallucinations or invented
///   extra sentences.
class PostTranscriptionAiCorrector {
  const PostTranscriptionAiCorrector();

  /// Fast local uncertainty assessment (0 cost, < 1 ms).
  static ({bool needsReview, bool highlyUncertain, String reason})
  assessLocally({
    required String rawTranscript,
    required double? confidence,
    required DetectedSpeechLocale detectedLocale,
  }) {
    final t = rawTranscript.trim();
    if (t.isEmpty) {
      return (
        needsReview: false,
        highlyUncertain: true,
        reason: 'empty transcript',
      );
    }
    if (t.contains('\uFFFD') || t.contains('???')) {
      return (
        needsReview: true,
        highlyUncertain: true,
        reason: 'corrupted characters detected',
      );
    }
    if (confidence != null && confidence < 0.45) {
      return (
        needsReview: true,
        highlyUncertain: true,
        reason: 'very low STT confidence (${confidence.toStringAsFixed(2)})',
      );
    }
    if (confidence != null && confidence < 0.72) {
      return (
        needsReview: true,
        highlyUncertain: false,
        reason: 'moderate STT confidence (${confidence.toStringAsFixed(2)})',
      );
    }
    // Check for obvious STT garbling (repeated identical words >= 3x or
    // isolated broken fragments in dialect/code-switched speech).
    final words = t.toLowerCase().split(RegExp(r'\s+'));
    var maxRun = 1;
    var curRun = 1;
    for (var i = 1; i < words.length; i++) {
      if (words[i] == words[i - 1] && words[i].length > 1) {
        curRun++;
        if (curRun > maxRun) maxRun = curRun;
      } else {
        curRun = 1;
      }
    }
    if (maxRun >= 3) {
      return (
        needsReview: true,
        highlyUncertain: true,
        reason: 'repeated recognition stutter',
      );
    }
    // Dialect/code-switched utterances benefit from light contextual check
    // only when confidence is unreported or below 0.82.
    if (detectedLocale.dialectCode.isNotEmpty &&
        (confidence == null || confidence < 0.82)) {
      return (
        needsReview: true,
        highlyUncertain: false,
        reason: 'dialect spelling verification (${detectedLocale.label})',
      );
    }
    return (needsReview: false, highlyUncertain: false, reason: 'high confidence');
  }

  Future<PostTranscriptionCorrectionResult> correctIfNeeded({
    required String rawTranscript,
    required double? confidence,
    required DetectedSpeechLocale detectedLocale,
    List<String> recentContextLines = const [],
    ModelProviderGateway? gateway,
    ProviderConnection? llmProvider,
    WorkspaceModel? llmModel,
    bool enableAiCorrection = true,
  }) async {
    final original = rawTranscript.trim();
    final check = assessLocally(
      rawTranscript: original,
      confidence: confidence,
      detectedLocale: detectedLocale,
    );

    if (original.isEmpty || !check.needsReview) {
      return PostTranscriptionCorrectionResult(
        originalText: original,
        correctedText: original,
        wasCorrected: false,
        uncertain: check.highlyUncertain,
        usedLlm: false,
        reason: check.reason,
      );
    }

    if (!enableAiCorrection ||
        gateway == null ||
        llmProvider == null ||
        llmModel == null) {
      return PostTranscriptionCorrectionResult(
        originalText: original,
        correctedText: original,
        wasCorrected: false,
        uncertain: check.highlyUncertain,
        usedLlm: false,
        reason: '${check.reason} (no LLM configured for post-correction)',
      );
    }

    try {
      final ctxBlock = recentContextLines.isEmpty
          ? ''
          : 'Recent conversation context:\n${recentContextLines.take(3).join('\n')}\n\n';
      final prompt =
          '${ctxBlock}Detected language: ${detectedLocale.label} (${detectedLocale.localeTag}).\n'
          'Raw speech transcription:\n"""\n$original\n"""\n\n'
          'Task: Fix ONLY obvious speech-to-text recognition errors, phonetic mishearings, '
          'or dialect spelling mistakes (including Moroccan Darija or code-switching) while '
          'preserving the speaker\'s exact intended meaning and language.\n'
          'Strict rules:\n'
          '1. NEVER invent missing words, facts, or extra sentences.\n'
          '2. If the transcript is incoherent or you are unsure what the speaker said, set "uncertain": true and keep the closest faithful wording.\n'
          '3. Reply ONLY with compact JSON: {"corrected":"...","changed":true|false,"uncertain":true|false}';

      final resp = await gateway
          .executeInteraction(
            provider: llmProvider,
            request: AnticInteractionRequest(
              modelIdentifier: llmModel.modelIdentifier,
              systemInstructions:
                  'You are a precise speech-to-text post-processor. Return strict JSON only.',
              messages: [AnticInteractionMessage.human(prompt)],
              temperature: 0.0,
              maxTokens: 180,
              stream: false,
            ),
          )
          .timeout(const Duration(seconds: 12));

      final body = resp.text.trim();
      final jsonStart = body.indexOf('{');
      final jsonEnd = body.lastIndexOf('}');
      if (jsonStart < 0 || jsonEnd <= jsonStart) {
        return PostTranscriptionCorrectionResult(
          originalText: original,
          correctedText: original,
          wasCorrected: false,
          uncertain: check.highlyUncertain,
          usedLlm: true,
          reason: 'unstructured AI output — kept original',
        );
      }

      final parsed =
          jsonDecode(body.substring(jsonStart, jsonEnd + 1)) as Map<String, dynamic>;
      final candidate = (parsed['corrected']?.toString() ?? '').trim();
      final uncertain = parsed['uncertain'] == true || check.highlyUncertain;

      // Guard against silent hallucination / invented extra content.
      final validCandidate =
          candidate.isNotEmpty &&
          candidate.length <= (original.length * 1.65 + 24);
      final finalText = validCandidate ? candidate : original;
      final changed = validCandidate && finalText != original;

      return PostTranscriptionCorrectionResult(
        originalText: original,
        correctedText: finalText,
        wasCorrected: changed,
        uncertain: uncertain,
        usedLlm: true,
        reason: changed ? 'AI context-corrected (${check.reason})' : check.reason,
      );
    } catch (_) {
      return PostTranscriptionCorrectionResult(
        originalText: original,
        correctedText: original,
        wasCorrected: false,
        uncertain: check.highlyUncertain,
        usedLlm: false,
        reason: '${check.reason} (AI correction skipped on timeout/error)',
      );
    }
  }
}
