import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../domain/platform/tts_service.dart';
import 'web_speech_bridge.dart';

/// Native desktop TTS implementation backed by:
/// - Windows: built-in `System.Speech.Synthesis.SpeechSynthesizer` (PowerShell)
///   with real Play, Pause, Resume, Stop, voice selection, and playback speed.
/// - macOS: native `say` CLI.
/// - Linux: `espeak-ng` / `spd-say`.
/// Gracefully reports [TtsPlaybackStatus.unsupported] on unsupported platforms.
class PlatformTtsService implements TtsService {
  final _ctrl = StreamController<TtsPlaybackState>.broadcast();
  TtsPlaybackState _state = const TtsPlaybackState();
  Process? _winWorker;
  Future<Process>? _winWorkerStarting;
  Future<void> _winWriteChain = Future<void>.value();
  Process? _unixProc;
  List<TtsVoice>? _cachedVoices;

  @override
  bool get isSupported => kIsWeb
      ? WebSpeechBridge.isTtsSupported
      : (Platform.isWindows || Platform.isMacOS || Platform.isLinux);

  @override
  TtsPlaybackState get state => _state;

  @override
  Stream<TtsPlaybackState> get stateStream => _ctrl.stream;

  void _emit(TtsPlaybackState next) {
    _state = next;
    if (!_ctrl.isClosed) _ctrl.add(next);
  }

  @override
  Future<List<TtsVoice>> listVoices() async {
    if (!isSupported) return const [];
    if (kIsWeb) {
      final voices = await WebSpeechBridge.listVoices();
      if (voices.isNotEmpty) _cachedVoices = voices;
      return voices;
    }
    if (_cachedVoices != null) return _cachedVoices!;

    try {
      if (Platform.isWindows) {
        final proc = await Process.start('powershell', [
          '-NoProfile',
          '-NonInteractive',
          '-WindowStyle',
          'Hidden',
          '-Command',
          '\$ProgressPreference = "SilentlyContinue"; '
              '[Console]::OutputEncoding = [System.Text.Encoding]::UTF8; '
              'Add-Type -AssemblyName System.Speech; '
              '\$s = New-Object System.Speech.Synthesis.SpeechSynthesizer; '
              '\$s.GetInstalledVoices() | Where-Object { \$_.Enabled } | '
              'ForEach-Object { "\$(\$_.VoiceInfo.Name)|\$(\$_.VoiceInfo.Culture.Name)" }',
        ]);
        unawaited(proc.stderr.drain<void>());
        final outFut = const Utf8Decoder(allowMalformed: true)
            .bind(proc.stdout)
            .join();
        final exitCode = await proc.exitCode.timeout(
          const Duration(seconds: 6),
          onTimeout: () {
            proc.kill(ProcessSignal.sigkill);
            return -1;
          },
        );
        if (exitCode == 0) {
          final lines = (await outFut).split(RegExp(r'\r?\n'));
          final voices = <TtsVoice>[];
          for (final l in lines) {
            final t = l.trim();
            if (t.isEmpty) continue;
            final parts = t.split('|');
            voices.add(
              TtsVoice(
                id: parts.first.trim(),
                name: parts.first.trim(),
                locale: parts.length > 1 ? parts[1].trim() : '',
              ),
            );
          }
          _cachedVoices = voices;
          return voices;
        }
      } else if (Platform.isMacOS) {
        final res = await Process.run('say', ['-v', '?']);
        if (res.exitCode == 0) {
          final voices = <TtsVoice>[];
          for (final l in res.stdout.toString().split('\n')) {
            final m = RegExp(r'^(\S+)\s+(\S+)').firstMatch(l.trim());
            if (m != null) {
              voices.add(
                TtsVoice(
                  id: m.group(1)!,
                  name: m.group(1)!,
                  locale: m.group(2) ?? '',
                ),
              );
            }
          }
          _cachedVoices = voices;
          return voices;
        }
      }
    } catch (_) {}
    return const [];
  }

  static String _encodeUtf16LeBase64(String script) {
    final units = script.codeUnits;
    final bytes = Uint8List(units.length * 2);
    for (var i = 0; i < units.length; i++) {
      bytes[i * 2] = units[i] & 0xFF;
      bytes[i * 2 + 1] = (units[i] >> 8) & 0xFF;
    }
    return base64Encode(bytes);
  }

  Future<Process> _ensureWindowsWorker() async {
    if (_winWorker != null) return _winWorker!;
    if (_winWorkerStarting != null) return _winWorkerStarting!;
    final starting = _spawnWindowsWorker();
    _winWorkerStarting = starting;
    try {
      return await starting;
    } finally {
      if (_winWorkerStarting == starting) {
        _winWorkerStarting = null;
      }
    }
  }

  /// Serializes all stdin writes/flushes to `_winWorker` so concurrent
  /// `speak()`, `pause()`, `resume()`, and `stop()` calls can NEVER throw
  /// `Bad state: StreamSink is bound to a stream`.
  Future<void> _sendWinCommand(
    Process worker,
    Map<String, dynamic> payload,
  ) {
    final prev = _winWriteChain;
    final next = prev.then((_) async {
      if (_winWorker != worker) return;
      try {
        worker.stdin.writeln(jsonEncode(payload));
        final flushFut = worker.stdin.flush();
        unawaited(flushFut.catchError((_) {}));
        await flushFut.timeout(const Duration(milliseconds: 600));
      } catch (_) {
        // Pipe broken or busy — kill worker cleanly so audio never hangs.
        if (_winWorker == worker) {
          _winWorker = null;
        }
        try {
          worker.kill();
        } catch (_) {}
      }
    });
    _winWriteChain = next.catchError((_) {});
    return next;
  }

  Future<Process> _spawnWindowsWorker() async {
    // Run synchronous SpeechSynthesizer.Speak() on a background thread with a
    // monotonic generation counter so {"event":"done"} fires deterministically
    // on every utterance without requiring a Win32/WPF message loop.
    const script = r'''
$ProgressPreference = 'SilentlyContinue'
[Console]::InputEncoding = [System.Text.Encoding]::UTF8
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
Add-Type -ReferencedAssemblies System.Speech -TypeDefinition @"
using System;
using System.Threading;
using System.Speech.Synthesis;
public class AnticWinTts {
  private readonly SpeechSynthesizer _synth = new SpeechSynthesizer();
  private readonly object _lock = new object();
  private int _gen = 0;
  public AnticWinTts() {
    _synth.SetOutputToDefaultAudioDevice();
  }
  public void Speak(string text, string voice, int rate) {
    int myGen = Interlocked.Increment(ref _gen);
    try { _synth.Resume(); } catch {}
    try { _synth.SpeakAsyncCancelAll(); } catch {}
    var t = new Thread(() => {
      try {
        lock (_lock) {
          if (Volatile.Read(ref _gen) != myGen) return;
          if (!string.IsNullOrEmpty(voice)) {
            try { _synth.SelectVoice(voice); } catch {}
          }
          int r = rate;
          if (r < -10) r = -10;
          if (r > 10) r = 10;
          _synth.Rate = r;
          var prompt = _synth.SpeakAsync(text);
          while (!prompt.IsCompleted) {
            if (Volatile.Read(ref _gen) != myGen) {
              try { _synth.SpeakAsyncCancel(prompt); } catch {}
              return;
            }
            Thread.Sleep(25);
          }
        }
      } catch (Exception ex) {
        if (Volatile.Read(ref _gen) == myGen) {
          string m = ex.Message.Replace("\"", "'");
          Console.Out.WriteLine("{\"event\":\"error\",\"message\":\"" + m + "\"}");
          Console.Out.Flush();
        }
        return;
      }
      if (Volatile.Read(ref _gen) == myGen) {
        Console.Out.WriteLine("{\"event\":\"done\"}");
        Console.Out.Flush();
      }
    });
    t.IsBackground = true;
    t.Start();
  }
  public void Pause() { try { _synth.Pause(); } catch {} }
  public void Resume() { try { _synth.Resume(); } catch {} }
  public void Stop() {
    Interlocked.Increment(ref _gen);
    try { _synth.Resume(); } catch {}
    try { _synth.SpeakAsyncCancelAll(); } catch {}
  }
}
"@
$tts = New-Object AnticWinTts
while (($line = [Console]::In.ReadLine()) -ne $null) {
  try {
    $cmd = $line | ConvertFrom-Json
    switch ($cmd.cmd) {
      "speak"  {
        $txt = if ($cmd.textB64) { [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String([string]$cmd.textB64)) } else { [string]$cmd.text }
        $tts.Speak($txt, [string]$cmd.voice, [int]$cmd.rate)
      }
      "pause"  { $tts.Pause() }
      "resume" { $tts.Resume() }
      "stop"   { $tts.Stop() }
    }
  } catch {
    $err = $_.Exception.Message.Replace('"', "'")
    [Console]::Out.WriteLine("{`"event`":`"error`",`"message`":`"$err`"}")
    [Console]::Out.Flush()
  }
}
''';
    final proc = await Process.start('powershell', [
      '-NoProfile',
      '-NonInteractive',
      '-EncodedCommand',
      _encodeUtf16LeBase64(script),
    ]);
    unawaited(proc.stderr.drain<void>());
    _winWorker = proc;
    proc.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .listen(
          (line) {
          final t = line.trim();
          if (t.isEmpty) return;
          try {
            final map = jsonDecode(t) as Map<String, dynamic>;
            if (map['event'] == 'done' &&
                _state.status == TtsPlaybackStatus.playing) {
              _emit(
                _state.copyWith(
                  status: TtsPlaybackStatus.idle,
                  activeMessageId: () => null,
                ),
              );
            } else if (map['event'] == 'error') {
              _emit(
                _state.copyWith(
                  status: TtsPlaybackStatus.error,
                  errorMessage: () => map['message']?.toString(),
                ),
              );
            }
          } catch (_) {}
        });
    unawaited(
      proc.exitCode.then((_) {
        if (_winWorker == proc) _winWorker = null;
      }),
    );
    return proc;
  }

  @override
  Future<void> speak({
    required String messageId,
    required String text,
    String? voiceId,
    double rate = 1.0,
  }) async {
    final cleaned = text
        .replaceAll(RegExp(r'```[\s\S]*?```'), ' code block ')
        .replaceAll(RegExp(r'[*_`#>]'), '')
        .trim();
    if (cleaned.isEmpty) return;
    if (!isSupported) {
      _emit(
        _state.copyWith(
          status: TtsPlaybackStatus.unsupported,
          errorMessage: () =>
              'Text-to-speech is not supported on this platform.',
        ),
      );
      return;
    }

    final clampedRate = rate.clamp(0.5, 2.0);
    _emit(
      _state.copyWith(
        status: TtsPlaybackStatus.playing,
        activeMessageId: () => messageId,
        selectedVoiceId: () => voiceId ?? _state.selectedVoiceId,
        rate: clampedRate,
        errorMessage: () => null,
      ),
    );

    try {
      if (kIsWeb) {
        await WebSpeechBridge.speak(
          text: cleaned,
          voiceId: voiceId ?? _state.selectedVoiceId ?? '',
          rate: clampedRate,
          onDone: () {
            if (_state.activeMessageId == messageId) {
              _emit(
                _state.copyWith(
                  status: TtsPlaybackStatus.idle,
                  activeMessageId: () => null,
                ),
              );
            }
          },
          onError: (err) {
            _emit(
              _state.copyWith(
                status: TtsPlaybackStatus.error,
                activeMessageId: () => null,
                errorMessage: () => err,
              ),
            );
          },
        );
      } else if (Platform.isWindows) {
        final worker = await _ensureWindowsWorker();
        if (_state.activeMessageId != messageId ||
            _state.status != TtsPlaybackStatus.playing) {
          return;
        }
        // Map 0.5x..2.0x to Windows SpeechSynthesizer Rate -5..+5
        final winRate = ((clampedRate - 1.0) * 5).round().clamp(-5, 5);
        await _sendWinCommand(worker, {
          'cmd': 'speak',
          'textB64': base64Encode(utf8.encode(cleaned)),
          'voice': voiceId ?? _state.selectedVoiceId ?? '',
          'rate': winRate,
        });
      } else if (Platform.isMacOS) {
        _unixProc?.kill();
        final wpm = (180 * clampedRate).round();
        final args = <String>[
          if (voiceId != null && voiceId.isNotEmpty) ...['-v', voiceId],
          '-r',
          '$wpm',
          cleaned,
        ];
        final p = await Process.start('say', args);
        _unixProc = p;
        unawaited(
          p.exitCode.then((_) {
            if (_unixProc == p && _state.activeMessageId == messageId) {
              _emit(
                _state.copyWith(
                  status: TtsPlaybackStatus.idle,
                  activeMessageId: () => null,
                ),
              );
            }
          }),
        );
      } else if (Platform.isLinux) {
        _unixProc?.kill();
        final wpm = (165 * clampedRate).round();
        final p = await Process.start('espeak-ng', ['-s', '$wpm', cleaned]);
        _unixProc = p;
        unawaited(
          p.exitCode.then((_) {
            if (_unixProc == p && _state.activeMessageId == messageId) {
              _emit(
                _state.copyWith(
                  status: TtsPlaybackStatus.idle,
                  activeMessageId: () => null,
                ),
              );
            }
          }),
        );
      }
    } catch (e) {
      _emit(
        _state.copyWith(
          status: TtsPlaybackStatus.error,
          activeMessageId: () => null,
          errorMessage: () => 'TTS playback unavailable: $e',
        ),
      );
    }
  }

  @override
  Future<void> pause() async {
    if (_state.status != TtsPlaybackStatus.playing) return;
    if (kIsWeb) {
      await WebSpeechBridge.pauseTts();
      _emit(_state.copyWith(status: TtsPlaybackStatus.paused));
      return;
    }
    if (!kIsWeb && Platform.isWindows && _winWorker != null) {
      final worker = _winWorker!;
      _emit(_state.copyWith(status: TtsPlaybackStatus.paused));
      await _sendWinCommand(worker, const {'cmd': 'pause'});
    } else {
      await stop();
    }
  }

  @override
  Future<void> resume() async {
    if (_state.status != TtsPlaybackStatus.paused) return;
    if (kIsWeb) {
      await WebSpeechBridge.resumeTts();
      _emit(_state.copyWith(status: TtsPlaybackStatus.playing));
      return;
    }
    if (!kIsWeb && Platform.isWindows && _winWorker != null) {
      final worker = _winWorker!;
      _emit(_state.copyWith(status: TtsPlaybackStatus.playing));
      await _sendWinCommand(worker, const {'cmd': 'resume'});
    }
  }

  @override
  Future<void> stop() async {
    // Emit idle immediately so UI stop indicators respond with zero latency
    // and concurrent rapid taps never race.
    _emit(
      _state.copyWith(
        status: TtsPlaybackStatus.idle,
        activeMessageId: () => null,
        errorMessage: () => null,
      ),
    );
    if (kIsWeb) {
      await WebSpeechBridge.stopTts();
    } else if (Platform.isWindows && _winWorker != null) {
      final worker = _winWorker!;
      await _sendWinCommand(worker, const {'cmd': 'stop'});
    }
    _unixProc?.kill();
    _unixProc = null;
  }

  @override
  void dispose() {
    _winWorker?.kill();
    _winWorker = null;
    _unixProc?.kill();
    _unixProc = null;
    _ctrl.close();
  }
}
