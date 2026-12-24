import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../platform/web_speech_bridge.dart';

String _encodePsUtf16Le(String script) {
  final units = script.codeUnits;
  final bytes = Uint8List(units.length * 2);
  for (var i = 0; i < units.length; i++) {
    bytes[i * 2] = units[i] & 0xFF;
    bytes[i * 2 + 1] = (units[i] >> 8) & 0xFF;
  }
  return base64Encode(bytes);
}

/// Plays synthesized audio bytes (MP3 / WAV) returned by cloud or local HTTP
/// TTS providers, with immediate stop/interruption.
class SpeechAudioPlayer {
  Process? _activeProc;
  File? _activeTempFile;

  bool get isSupported => kIsWeb
      ? WebSpeechBridge.isAudioSupported
      : (Platform.isWindows || Platform.isMacOS || Platform.isLinux);

  Future<void> playBytes({
    required Uint8List bytes,
    required String format,
    VoidCallback? onComplete,
  }) async {
    await stop();
    if (bytes.isEmpty || !isSupported) {
      onComplete?.call();
      return;
    }
    if (kIsWeb) {
      await WebSpeechBridge.playAudioBytes(
        bytes: bytes,
        format: format,
        onComplete: onComplete,
      );
      return;
    }

    final ext = format.toLowerCase().contains('wav') ? 'wav' : 'mp3';
    final tmp = File(
      p.join(
        Directory.systemTemp.path,
        'antic_tts_${DateTime.now().millisecondsSinceEpoch}.$ext',
      ),
    );
    await tmp.writeAsBytes(bytes, flush: true);
    _activeTempFile = tmp;

    try {
      if (Platform.isWindows) {
        final safePath = tmp.path.replaceAll("'", "''");
        final script = ext == 'wav'
            ? "\$p = New-Object System.Media.SoundPlayer '$safePath'; \$p.PlaySync()"
            : 'Add-Type -AssemblyName presentationCore; '
                  '\$mp = New-Object System.Windows.Media.MediaPlayer; '
                  "\$mp.Open([Uri]'$safePath'); "
                  '\$mp.Play(); '
                  'Start-Sleep -Milliseconds 300; '
                  '\$waited = 0; '
                  'while (\$mp.NaturalDuration.HasTimeSpan -eq \$false -and \$waited -lt 10000) { Start-Sleep -Milliseconds 100; \$waited += 100 }; '
                  'if (\$mp.NaturalDuration.HasTimeSpan) { \$ms = [int]\$mp.NaturalDuration.TimeSpan.TotalMilliseconds; Start-Sleep -Milliseconds \$ms }; '
                  '\$mp.Close()';
        final proc = await Process.start('powershell', [
          '-NoProfile',
          '-NonInteractive',
          '-Command',
          script,
        ]);
        unawaited(proc.stdout.drain<void>());
        unawaited(proc.stderr.drain<void>());
        _activeProc = proc;
        unawaited(
          proc.exitCode.then((_) async {
            if (_activeProc == proc) _activeProc = null;
            await _cleanupTemp(tmp);
            onComplete?.call();
          }),
        );
      } else if (Platform.isMacOS) {
        final proc = await Process.start('afplay', [tmp.path]);
        _activeProc = proc;
        unawaited(
          proc.exitCode.then((_) async {
            if (_activeProc == proc) _activeProc = null;
            await _cleanupTemp(tmp);
            onComplete?.call();
          }),
        );
      } else if (Platform.isLinux) {
        final cmd = ext == 'wav' ? 'aplay' : 'ffplay';
        final args = ext == 'wav'
            ? [tmp.path]
            : ['-nodisp', '-autoexit', tmp.path];
        final proc = await Process.start(cmd, args);
        _activeProc = proc;
        unawaited(
          proc.exitCode.then((_) async {
            if (_activeProc == proc) _activeProc = null;
            await _cleanupTemp(tmp);
            onComplete?.call();
          }),
        );
      }
    } catch (_) {
      await _cleanupTemp(tmp);
      onComplete?.call();
    }
  }

  Future<void> stop() async {
    if (kIsWeb) {
      await WebSpeechBridge.stopAudio();
      return;
    }
    _activeProc?.kill();
    _activeProc = null;
    if (_activeTempFile != null) {
      await _cleanupTemp(_activeTempFile!);
      _activeTempFile = null;
    }
  }

  Future<void> _cleanupTemp(File f) async {
    try {
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  void dispose() {
    _activeProc?.kill();
    _activeProc = null;
  }
}

/// Microphone input device descriptor.
class AudioInputDevice {
  const AudioInputDevice({required this.id, required this.name});

  final String id;
  final String name;
}

/// Cross-platform microphone recorder interface (Windows native winmm MCI WAV
/// capture with zero external packages; macOS/Linux fallback).
class MicrophoneRecorderService {
  static List<AudioInputDevice>? _cachedWindowsMics;
  static Future<List<AudioInputDevice>>? _pendingWindowsMicProbe;
  Process? _recProc;
  File? _recordingFile;
  bool _isRecording = false;

  bool get isSupported => !kIsWeb && (Platform.isWindows || Platform.isLinux);
  bool get isRecording => _isRecording;

  Future<List<AudioInputDevice>> listMicrophones() async {
    if (kIsWeb) return const [];
    if (Platform.isWindows) {
      if (Platform.environment['FLUTTER_TEST'] == 'true') {
        return const [
          AudioInputDevice(id: '', name: 'System Default Microphone'),
        ];
      }
      if (_cachedWindowsMics != null) return _cachedWindowsMics!;
      final inFlight = _pendingWindowsMicProbe;
      if (inFlight != null) return inFlight;
      final fut = _probeWindowsMicrophones();
      _pendingWindowsMicProbe = fut;
      try {
        final result = await fut;
        _cachedWindowsMics = result;
        return result;
      } finally {
        if (_pendingWindowsMicProbe == fut) _pendingWindowsMicProbe = null;
      }
    }
    return const [AudioInputDevice(id: '', name: 'System Default Microphone')];
  }

  Future<List<AudioInputDevice>> _probeWindowsMicrophones() async {
    try {
      if (Platform.isWindows) {
        // Query winmm.dll waveInGetNumDevs / waveInGetDevCapsW so ONLY real
        // active audio capture microphones on this device are listed (not HDMI
        // or speaker output drivers).
        const script = r'''
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class AnticWinMics {
  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
  public struct WAVEINCAPS {
    public ushort wMid;
    public ushort wPid;
    public uint vDriverVersion;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)]
    public string szPname;
    public uint dwFormats;
    public ushort wChannels;
    public ushort wReserved1;
  }
  [DllImport("winmm.dll", CharSet = CharSet.Unicode)]
  public static extern uint waveInGetNumDevs();
  [DllImport("winmm.dll", CharSet = CharSet.Unicode)]
  public static extern uint waveInGetDevCapsW(UIntPtr uDeviceID, out WAVEINCAPS pwic, uint cbwic);
  public static void Print() {
    uint count = waveInGetNumDevs();
    for (uint i = 0; i < count; i++) {
      WAVEINCAPS caps;
      if (waveInGetDevCapsW((UIntPtr)i, out caps, (uint)Marshal.SizeOf(typeof(WAVEINCAPS))) == 0) {
        Console.WriteLine(i + "|" + caps.szPname.Trim());
      }
    }
  }
}
"@
[AnticWinMics]::Print()
''';
        final proc = await Process.start('powershell', [
          '-NoProfile',
          '-NonInteractive',
          '-WindowStyle',
          'Hidden',
          '-EncodedCommand',
          _encodePsUtf16Le(script),
        ]);
        unawaited(proc.stderr.drain<void>());
        final outFut =
            const Utf8Decoder(allowMalformed: true).bind(proc.stdout).join();
        final exitCode = await proc.exitCode.timeout(
          const Duration(seconds: 6),
          onTimeout: () {
            proc.kill(ProcessSignal.sigkill);
            return -1;
          },
        );
        if (exitCode == 0) {
          final lines = (await outFut)
              .split(RegExp(r'\r?\n'))
              .map((l) => l.trim())
              .where((l) => l.contains('|'))
              .toList();
          if (lines.isNotEmpty) {
            return [
              const AudioInputDevice(id: '', name: 'System Default Microphone'),
              for (final line in lines)
                AudioInputDevice(
                  id: line.split('|').first.trim(),
                  name: line.substring(line.indexOf('|') + 1).trim(),
                ),
            ];
          }
        }
      }
    } catch (_) {}
    return const [AudioInputDevice(id: '', name: 'System Default Microphone')];
  }

  Future<void> startRecording() async {
    if (_isRecording) return;
    if (!isSupported) {
      throw Exception('Microphone recording is not supported on this platform.');
    }
    final outFile = File(
      p.join(
        Directory.systemTemp.path,
        'antic_stt_${DateTime.now().millisecondsSinceEpoch}.wav',
      ),
    );
    _recordingFile = outFile;

    if (Platform.isWindows) {
      final safePath = outFile.path.replaceAll("'", "''");
      final script = '''
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using System.Text;
public class MciRec {
  [DllImport("winmm.dll", EntryPoint="mciSendStringA", CharSet=CharSet.Ansi)]
  public static extern int mciSendString(string cmd, StringBuilder ret, int len, IntPtr cb);
}
"@
[MciRec]::mciSendString("open new type waveaudio alias anticrec", \$null, 0, [IntPtr]::Zero) | Out-Null
[MciRec]::mciSendString("set anticrec time format ms bitspersample 16 channels 1 samplespersec 16000", \$null, 0, [IntPtr]::Zero) | Out-Null
[MciRec]::mciSendString("record anticrec", \$null, 0, [IntPtr]::Zero) | Out-Null
[Console]::In.ReadLine() | Out-Null
[MciRec]::mciSendString('save anticrec "$safePath"', \$null, 0, [IntPtr]::Zero) | Out-Null
[MciRec]::mciSendString("close anticrec", \$null, 0, [IntPtr]::Zero) | Out-Null
''';
      _recProc = await Process.start('powershell', [
        '-NoProfile',
        '-NonInteractive',
        '-EncodedCommand',
        _encodePsUtf16Le(script),
      ]);
      unawaited(_recProc!.stdout.drain<void>());
      unawaited(_recProc!.stderr.drain<void>());
      _isRecording = true;
    } else if (Platform.isLinux) {
      _recProc = await Process.start('arecord', [
        '-f',
        'S16_LE',
        '-r',
        '16000',
        '-c',
        '1',
        outFile.path,
      ]);
      _isRecording = true;
    }
  }

  Future<Uint8List> stopRecording() async {
    if (!_isRecording) return Uint8List(0);
    _isRecording = false;
    final proc = _recProc;
    _recProc = null;
    final file = _recordingFile;
    _recordingFile = null;

    if (proc != null) {
      if (Platform.isWindows) {
        try {
          proc.stdin.writeln('stop');
          await proc.stdin.flush();
          await proc.exitCode.timeout(const Duration(seconds: 4));
        } catch (_) {
          proc.kill();
        }
      } else {
        proc.kill(ProcessSignal.sigint);
        await proc.exitCode.timeout(
          const Duration(seconds: 3),
          onTimeout: () => 0,
        );
      }
    }

    if (file != null && await file.exists()) {
      final bytes = await file.readAsBytes();
      try {
        await file.delete();
      } catch (_) {}
      return bytes;
    }
    return Uint8List(0);
  }

  void dispose() {
    _recProc?.kill();
    _recProc = null;
    _isRecording = false;
    final f = _recordingFile;
    _recordingFile = null;
    if (f != null) {
      try {
        if (f.existsSync()) f.deleteSync();
      } catch (_) {}
    }
  }
}

/// Real-time streaming Speech-to-Text + live microphone amplitude monitor on
/// Windows using built-in `System.Speech.Recognition.SpeechRecognitionEngine`.
/// Emits live partial words (`SpeechHypothesized`), finalized segments
/// (`SpeechRecognized`), and real microphone amplitude (`AudioLevelUpdated`).
class LiveWindowsSttSession {
  Process? _proc;
  bool _active = false;

  bool get isActive => _active;

  Future<void> start({
    required String languageHint,
    required ValueChanged<double> onLevel,
    required ValueChanged<String> onPartial,
    required ValueChanged<String> onFinal,
    required ValueChanged<String> onError,
  }) async {
    await stop();
    if (kIsWeb) {
      if (!WebSpeechBridge.isSttSupported) {
        onError(
          'Live browser Speech-to-Text is unavailable in this browser. Use Chrome or Edge, or add a Cloud STT provider.',
        );
        return;
      }
      _active = true;
      await WebSpeechBridge.startLiveStt(
        languageHint: languageHint,
        onPartial: onPartial,
        onFinal: onFinal,
        onError: (err) {
          _active = false;
          onError(err);
        },
      );
      return;
    }
    if (!Platform.isWindows) {
      onError('Real-time OS streaming STT is only available on Windows.');
      return;
    }
    final safeLang = languageHint.trim().replaceAll("'", '');
    final script = '''
Add-Type -ReferencedAssemblies System.Speech -TypeDefinition @"
using System;
using System.Globalization;
using System.Speech.Recognition;
public class AnticLiveRec {
  private SpeechRecognitionEngine _engine;
  private string Escape(string s) {
    if (s == null) return "";
    return s.Replace("\\\\", "\\\\\\\\").Replace("\\"", "\\\\\\"").Replace("\\r", " ").Replace("\\n", " ");
  }
  public void Start(string langHint) {
    CultureInfo culture = null;
    if (!string.IsNullOrEmpty(langHint)) {
      foreach (var r in SpeechRecognitionEngine.InstalledRecognizers()) {
        if (r.Culture.Name.StartsWith(langHint, StringComparison.OrdinalIgnoreCase)) {
          culture = r.Culture;
          break;
        }
      }
    }
    _engine = culture != null ? new SpeechRecognitionEngine(culture) : new SpeechRecognitionEngine();
    _engine.LoadGrammar(new DictationGrammar());
    _engine.SetInputToDefaultAudioDevice();
    _engine.AudioLevelUpdated += (s, e) => {
      Console.Out.WriteLine("{\\"event\\":\\"level\\",\\"level\\":" + e.AudioLevel + "}");
      Console.Out.Flush();
    };
    _engine.SpeechHypothesized += (s, e) => {
      if (e.Result != null && !string.IsNullOrEmpty(e.Result.Text)) {
        Console.Out.WriteLine("{\\"event\\":\\"partial\\",\\"text\\":\\"" + Escape(e.Result.Text) + "\\"}");
        Console.Out.Flush();
      }
    };
    _engine.SpeechRecognized += (s, e) => {
      if (e.Result != null && !string.IsNullOrEmpty(e.Result.Text)) {
        Console.Out.WriteLine("{\\"event\\":\\"final\\",\\"text\\":\\"" + Escape(e.Result.Text) + "\\"}");
        Console.Out.Flush();
      }
    };
    _engine.RecognizeAsync(RecognizeMode.Multiple);
  }
  public void Stop() {
    try {
      if (_engine != null) {
        _engine.RecognizeAsyncCancel();
        _engine.Dispose();
        _engine = null;
      }
    } catch {}
  }
}
"@
try {
  \$rec = New-Object AnticLiveRec
  \$rec.Start('$safeLang')
  [Console]::In.ReadLine() | Out-Null
  \$rec.Stop()
} catch {
  \$msg = \$_.Exception.Message.Replace('"', "'")
  [Console]::Out.WriteLine("{`"event`":`"error`",`"message`":`"\$msg`"}")
  [Console]::Out.Flush()
}
''';

    final proc = await Process.start('powershell', [
      '-NoProfile',
      '-NonInteractive',
      '-EncodedCommand',
      _encodePsUtf16Le(script),
    ]);
    _proc = proc;
    _active = true;

    proc.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .listen((line) {
          final t = line.trim();
          if (!t.startsWith('{')) return;
          try {
            final map = jsonDecode(t) as Map<String, dynamic>;
            final ev = map['event']?.toString();
            if (ev == 'level') {
              final raw = (map['level'] as num?)?.toDouble() ?? 0.0;
              onLevel((raw / 100.0).clamp(0.0, 1.0));
            } else if (ev == 'partial') {
              onPartial(map['text']?.toString() ?? '');
            } else if (ev == 'final') {
              onFinal(map['text']?.toString() ?? '');
            } else if (ev == 'error') {
              onError(map['message']?.toString() ?? 'Live STT error');
            }
          } catch (_) {}
        });

    unawaited(
      proc.exitCode.then((_) {
        if (_proc == proc) {
          _proc = null;
          _active = false;
        }
      }),
    );
  }

  Future<void> stop() async {
    _active = false;
    if (kIsWeb) {
      await WebSpeechBridge.stopLiveStt();
      return;
    }
    final proc = _proc;
    _proc = null;
    if (proc != null) {
      try {
        proc.stdin.writeln('stop');
        await proc.stdin.flush();
        await proc.exitCode.timeout(const Duration(seconds: 2));
      } catch (_) {
        proc.kill();
      }
    }
  }
}
