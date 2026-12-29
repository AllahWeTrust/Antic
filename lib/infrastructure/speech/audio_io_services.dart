import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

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
  int _playGen = 0;

  bool get isSupported => kIsWeb
      ? WebSpeechBridge.isAudioSupported
      : (Platform.isWindows || Platform.isMacOS || Platform.isLinux);

  Future<void> playBytes({
    required Uint8List bytes,
    required String format,
    VoidCallback? onComplete,
    ValueChanged<String>? onError,
  }) async {
    final gen = ++_playGen;
    await stop();
    if (gen != _playGen) return;
    if (bytes.isEmpty || !isSupported) {
      if (bytes.isEmpty) {
        onError?.call('TTS returned empty audio bytes.');
      }
      onComplete?.call();
      return;
    }
    final isWav = format.toLowerCase().contains('wav') ||
        (bytes.length >= 12 &&
            bytes[0] == 0x52 &&
            bytes[1] == 0x49 &&
            bytes[2] == 0x46 &&
            bytes[3] == 0x46);
    if (isWav && bytes.length <= 44) {
      onError?.call('TTS returned an empty WAV header (${bytes.length} bytes).');
      onComplete?.call();
      return;
    }
    if (kIsWeb) {
      await WebSpeechBridge.playAudioBytes(
        bytes: bytes,
        format: isWav ? 'wav' : format,
        onComplete: onComplete,
      );
      return;
    }

    final ext = isWav ? 'wav' : 'mp3';
    final tmp = File(
      p.join(
        Directory.systemTemp.path,
        'antic_tts_${DateTime.now().millisecondsSinceEpoch}.$ext',
      ),
    );
    try {
      await tmp.writeAsBytes(bytes, flush: true);
    } catch (e) {
      onError?.call('Failed to write temporary TTS audio file: $e');
      onComplete?.call();
      return;
    }
    if (gen != _playGen) {
      try {
        await tmp.delete();
      } catch (_) {}
      return;
    }
    _activeTempFile = tmp;

    try {
      if (Platform.isWindows) {
        final safePath = tmp.path.replaceAll("'", "''");
        // Try fast native SoundPlayer for PCM WAV first, automatically falling
        // back to WPF MediaPlayer (supports float32 WAV, 24-bit WAV, MP3, M4A)
        // if SoundPlayer rejects the codec — and surface real playback errors.
        final script = isWav
            ? '''
\$ErrorActionPreference = 'Stop'
try {
  \$p = New-Object System.Media.SoundPlayer '$safePath'
  \$p.Load()
  \$p.PlaySync()
} catch {
  Add-Type -AssemblyName presentationCore
  \$mp = New-Object System.Windows.Media.MediaPlayer
  \$mp.Open([Uri]'$safePath')
  \$mp.Play()
  \$waited = 0
  while (\$mp.NaturalDuration.HasTimeSpan -eq \$false -and \$waited -lt 10000) { Start-Sleep -Milliseconds 50; \$waited += 50 }
  if (\$mp.NaturalDuration.HasTimeSpan) { \$ms = [int]\$mp.NaturalDuration.TimeSpan.TotalMilliseconds; if (\$ms -gt 0) { Start-Sleep -Milliseconds (\$ms + 120) } }
  \$mp.Close()
}
'''
            : '''
\$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName presentationCore
\$mp = New-Object System.Windows.Media.MediaPlayer
\$mp.Open([Uri]'$safePath')
\$mp.Play()
\$waited = 0
while (\$mp.NaturalDuration.HasTimeSpan -eq \$false -and \$waited -lt 10000) { Start-Sleep -Milliseconds 50; \$waited += 50 }
if (\$mp.NaturalDuration.HasTimeSpan) { \$ms = [int]\$mp.NaturalDuration.TimeSpan.TotalMilliseconds; if (\$ms -gt 0) { Start-Sleep -Milliseconds (\$ms + 120) } }
\$mp.Close()
''';
        final proc = await Process.start('powershell', [
          '-NoProfile',
          '-NonInteractive',
          '-WindowStyle',
          'Hidden',
          '-EncodedCommand',
          _encodePsUtf16Le(script),
        ]);
        unawaited(proc.stdout.drain<void>());
        final errBuf = StringBuffer();
        final errSub = const Utf8Decoder(allowMalformed: true)
            .bind(proc.stderr)
            .listen(errBuf.write);
        _activeProc = proc;
        unawaited(
          proc.exitCode.then((code) async {
            await errSub.cancel();
            final wasCancelled = gen != _playGen;
            if (_activeProc == proc) _activeProc = null;
            await _cleanupTemp(tmp);
            if (!wasCancelled && code != 0) {
              final errTxt = errBuf.toString().trim();
              onError?.call(
                errTxt.isNotEmpty
                    ? 'Windows audio playback failed: $errTxt'
                    : 'Windows audio playback failed (exit code $code).',
              );
            }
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
        String cmd = ext == 'wav' ? 'aplay' : 'ffplay';
        if (cmd == 'ffplay') {
          final home = Platform.environment['HOME'] ?? '';
          final xdg = Platform.environment['XDG_DATA_HOME'] ??
              (home.isNotEmpty ? p.join(home, '.local', 'share') : '');
          for (final cand in [
            if (xdg.isNotEmpty) p.join(xdg, 'antic', 'ANTIC', 'bin', 'ffplay'),
            if (xdg.isNotEmpty) p.join(xdg, 'ANTIC', 'bin', 'ffplay'),
          ]) {
            if (await File(cand).exists()) {
              cmd = cand;
              break;
            }
          }
        }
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

/// Cross-platform microphone recorder interface (Windows native winmm waveIn
/// 16kHz PCM capture with real-time RMS audio-level streaming; Linux `arecord`
/// raw PCM capture with live RMS levels).
class MicrophoneRecorderService {
  static List<AudioInputDevice>? _cachedWindowsMics;
  static Future<List<AudioInputDevice>>? _pendingWindowsMicProbe;
  Process? _recProc;
  File? _recordingFile;
  StreamSubscription<String>? _stdoutSub;
  StreamSubscription<String>? _stderrSub;
  StreamSubscription<List<int>>? _rawPcmSub;
  BytesBuilder? _linuxPcm;
  bool _isRecording = false;
  bool _recorderReady = false;
  String? _lastCaptureError;

  bool get isSupported => !kIsWeb && (Platform.isWindows || Platform.isLinux);
  bool get isRecording => _isRecording;
  String? get lastCaptureError => _lastCaptureError;

  static Uint8List _wrapPcm16MonoWav(
    Uint8List pcmBytes, {
    int sampleRate = 16000,
  }) {
    final dataLen = pcmBytes.length;
    final byteRate = sampleRate * 2;
    final out = ByteData(44 + dataLen);
    // RIFF header
    out.setUint8(0, 0x52); // R
    out.setUint8(1, 0x49); // I
    out.setUint8(2, 0x46); // F
    out.setUint8(3, 0x46); // F
    out.setUint32(4, 36 + dataLen, Endian.little);
    out.setUint8(8, 0x57); // W
    out.setUint8(9, 0x41); // A
    out.setUint8(10, 0x56); // V
    out.setUint8(11, 0x45); // E
    // fmt chunk
    out.setUint8(12, 0x66); // f
    out.setUint8(13, 0x6D); // m
    out.setUint8(14, 0x74); // t
    out.setUint8(15, 0x20); // ' '
    out.setUint32(16, 16, Endian.little); // PCM fmt chunk size
    out.setUint16(20, 1, Endian.little); // PCM format
    out.setUint16(22, 1, Endian.little); // 1 channel (mono)
    out.setUint32(24, sampleRate, Endian.little);
    out.setUint32(28, byteRate, Endian.little);
    out.setUint16(32, 2, Endian.little); // block align
    out.setUint16(34, 16, Endian.little); // bits per sample
    // data chunk
    out.setUint8(36, 0x64); // d
    out.setUint8(37, 0x61); // a
    out.setUint8(38, 0x74); // t
    out.setUint8(39, 0x61); // a
    out.setUint32(40, dataLen, Endian.little);
    final result = out.buffer.asUint8List();
    result.setRange(44, 44 + dataLen, pcmBytes);
    return result;
  }

  static double _computePcm16RmsLevel(List<int> bytes) {
    final samples = bytes.length ~/ 2;
    if (samples <= 0) return 0.0;
    double sumSq = 0.0;
    for (var i = 0; i + 1 < bytes.length; i += 2) {
      var s = bytes[i] | (bytes[i + 1] << 8);
      if (s >= 32768) s -= 65536;
      final norm = s / 32768.0;
      sumSq += norm * norm;
    }
    final rms = sumSq > 0 ? math.sqrt(sumSq / samples) : 0.0;
    // Gentle speech curve: quiet room stays <0.04, normal speaking spans 0.18..0.95
    return (rms * 5.2).clamp(0.0, 1.0);
  }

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
$ProgressPreference = 'SilentlyContinue'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using System.Text;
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
        string b64 = Convert.ToBase64String(Encoding.UTF8.GetBytes((caps.szPname ?? "").Trim()));
        Console.WriteLine(i + "|" + b64);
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
                  name: decodeSttUtf8Base64(
                    line.substring(line.indexOf('|') + 1).trim(),
                  ),
                ),
            ];
          }
        }
      }
    } catch (_) {}
    return const [AudioInputDevice(id: '', name: 'System Default Microphone')];
  }

  Future<void> startRecording({
    String deviceId = '',
    ValueChanged<double>? onLevel,
    ValueChanged<String>? onError,
  }) async {
    if (_isRecording || _starting) return;
    if (!isSupported) {
      throw Exception('Microphone recording is not supported on this platform.');
    }
    _starting = true;
    try {
      await _startRecordingInner(
        deviceId: deviceId,
        onLevel: onLevel,
        onError: onError,
      );
    } finally {
      _starting = false;
    }
  }

  bool _starting = false;

  Future<void> _startRecordingInner({
    String deviceId = '',
    ValueChanged<double>? onLevel,
    ValueChanged<String>? onError,
  }) async {
    _lastCaptureError = null;
    final outFile = File(
      p.join(
        Directory.systemTemp.path,
        'antic_stt_${DateTime.now().millisecondsSinceEpoch}.wav',
      ),
    );
    _recordingFile = outFile;

    if (Platform.isWindows) {
      final safePath = outFile.path.replaceAll("'", "''");
      final parsedDev = int.tryParse(deviceId.trim());
      // WAVE_MAPPER = 0xFFFFFFFF (-1) uses system default microphone.
      final devLiteral = (parsedDev != null && parsedDev >= 0)
          ? '$parsedDev'
          : '-1';
      // Genuine winmm.dll waveIn 16kHz 16-bit mono PCM capture with 4x 80ms
      // ring buffers: emits live RMS `LVL:<0.000>` every 80ms AND writes a
      // valid RIFF PCM WAV file on stop. Zero external tools required.
      final script = '''
\$ProgressPreference = 'SilentlyContinue'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
Add-Type -TypeDefinition @"
using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;

public class AnticWaveRecorder {
  private const uint WAVE_MAPPER = 0xFFFFFFFF;
  private const uint CALLBACK_NULL = 0x00000000;
  private const uint WHDR_DONE = 0x00000001;

  [StructLayout(LayoutKind.Sequential)]
  private struct WAVEFORMATEX {
    public ushort wFormatTag;
    public ushort nChannels;
    public uint nSamplesPerSec;
    public uint nAvgBytesPerSec;
    public ushort nBlockAlign;
    public ushort wBitsPerSample;
    public ushort cbSize;
  }

  [StructLayout(LayoutKind.Sequential)]
  private struct WAVEHDR {
    public IntPtr lpData;
    public uint dwBufferLength;
    public uint dwBytesRecorded;
    public IntPtr dwUser;
    public uint dwFlags;
    public uint dwLoops;
    public IntPtr lpNext;
    public IntPtr reserved;
  }

  [DllImport("winmm.dll")]
  private static extern uint waveInOpen(out IntPtr phwi, uint uDeviceID, ref WAVEFORMATEX pwfx, IntPtr dwCallback, IntPtr dwInstance, uint fdwOpen);
  [DllImport("winmm.dll")]
  private static extern uint waveInPrepareHeader(IntPtr hwi, IntPtr pwh, uint cbwh);
  [DllImport("winmm.dll")]
  private static extern uint waveInUnprepareHeader(IntPtr hwi, IntPtr pwh, uint cbwh);
  [DllImport("winmm.dll")]
  private static extern uint waveInAddBuffer(IntPtr hwi, IntPtr pwh, uint cbwh);
  [DllImport("winmm.dll")]
  private static extern uint waveInStart(IntPtr hwi);
  [DllImport("winmm.dll")]
  private static extern uint waveInStop(IntPtr hwi);
  [DllImport("winmm.dll")]
  private static extern uint waveInReset(IntPtr hwi);
  [DllImport("winmm.dll")]
  private static extern uint waveInClose(IntPtr hwi);

  public static void Record(string outPath, int devIdx) {
    const int sampleRate = 16000;
    const int bufCount = 6;
    const int bufBytes = 1280; // 40ms @ 16kHz 16-bit mono (25 FPS smooth live waveform)
    string stopPath = outPath + ".stop";
    string pcmPath = outPath + ".pcm";
    var fmt = new WAVEFORMATEX {
      wFormatTag = 1,
      nChannels = 1,
      nSamplesPerSec = sampleRate,
      nAvgBytesPerSec = sampleRate * 2,
      nBlockAlign = 2,
      wBitsPerSample = 16,
      cbSize = 0
    };
    uint uDev = devIdx >= 0 ? (uint)devIdx : WAVE_MAPPER;
    IntPtr hwi;
    uint rc = waveInOpen(out hwi, uDev, ref fmt, IntPtr.Zero, IntPtr.Zero, CALLBACK_NULL);
    if (rc != 0 && uDev != WAVE_MAPPER) {
      rc = waveInOpen(out hwi, WAVE_MAPPER, ref fmt, IntPtr.Zero, IntPtr.Zero, CALLBACK_NULL);
    }
    if (rc != 0) {
      Console.WriteLine("ERR:Microphone open failed (WinMM code " + rc + "). Check Windows microphone privacy permissions.");
      Console.Out.Flush();
      return;
    }

    int hdrSize = Marshal.SizeOf(typeof(WAVEHDR));
    IntPtr[] hdrPtrs = new IntPtr[bufCount];
    IntPtr[] dataPtrs = new IntPtr[bufCount];
    byte[] chunk = new byte[bufBytes];
    var pcm = new MemoryStream(65536);

    bool stopFlag = false;
    var stopThread = new Thread(() => {
      try { Console.In.ReadLine(); } catch {}
      stopFlag = true;
    }) { IsBackground = true };
    stopThread.Start();

    FileStream livePcmFs = null;
    try {
      livePcmFs = new FileStream(pcmPath, FileMode.Create, FileAccess.Write, FileShare.ReadWrite);
      for (int i = 0; i < bufCount; i++) {
        dataPtrs[i] = Marshal.AllocHGlobal(bufBytes);
        hdrPtrs[i] = Marshal.AllocHGlobal(hdrSize);
        var hdr = new WAVEHDR {
          lpData = dataPtrs[i],
          dwBufferLength = (uint)bufBytes,
          dwBytesRecorded = 0,
          dwFlags = 0
        };
        Marshal.StructureToPtr(hdr, hdrPtrs[i], false);
        waveInPrepareHeader(hwi, hdrPtrs[i], (uint)hdrSize);
        waveInAddBuffer(hwi, hdrPtrs[i], (uint)hdrSize);
      }

      waveInStart(hwi);
      Console.WriteLine("READY");
      Console.Out.Flush();

      int flushCounter = 0;
      double smoothFloor = 0.004;
      while (!stopFlag && !File.Exists(stopPath)) {
        bool anyDone = false;
        for (int i = 0; i < bufCount; i++) {
          var hdr = (WAVEHDR)Marshal.PtrToStructure(hdrPtrs[i], typeof(WAVEHDR));
          if ((hdr.dwFlags & WHDR_DONE) != 0) {
            anyDone = true;
            int n = (int)Math.Min(hdr.dwBytesRecorded, (uint)bufBytes);
            if (n > 0) {
              Marshal.Copy(dataPtrs[i], chunk, 0, n);
              pcm.Write(chunk, 0, n);
              livePcmFs.Write(chunk, 0, n);
              if (++flushCounter >= 6) {
                livePcmFs.Flush();
                flushCounter = 0;
              }
              double sumSq = 0.0;
              double peak = 0.0;
              int zeroCrossings = 0;
              short prev = 0;
              int samples = n / 2;
              for (int s = 0; s < n - 1; s += 2) {
                short sample = (short)(chunk[s] | (chunk[s + 1] << 8));
                double norm = sample / 32768.0;
                double absN = Math.Abs(norm);
                if (absN > peak) peak = absN;
                sumSq += norm * norm;
                if (s > 0 && ((sample >= 0 && prev < 0) || (sample < 0 && prev >= 0))) {
                  zeroCrossings++;
                }
                prev = sample;
              }
              double rms = samples > 0 ? Math.Sqrt(sumSq / samples) : 0.0;
              // Adaptive ambient floor so room hum stays subtle while spoken voice & pitch peaks pop
              if (rms < smoothFloor * 1.4) {
                smoothFloor = smoothFloor * 0.92 + rms * 0.08;
              }
              double netRms = Math.Max(0.0, rms - smoothFloor * 0.85);
              double zcrNorm = samples > 1 ? Math.Min(1.0, (double)zeroCrossings / (samples * 0.28)) : 0.0;
              double perceptual = Math.Pow(Math.Min(1.0, netRms * 11.5), 0.56);
              double lvl = Math.Min(1.0, Math.Max(0.0, perceptual * (0.78 + 0.22 * zcrNorm) + peak * 0.16));
              Console.WriteLine("LVL:" + lvl.ToString("0.000", System.Globalization.CultureInfo.InvariantCulture));
              Console.Out.Flush();
            }
            hdr.dwBytesRecorded = 0;
            hdr.dwFlags &= ~WHDR_DONE;
            Marshal.StructureToPtr(hdr, hdrPtrs[i], false);
            if (!stopFlag && !File.Exists(stopPath)) {
              waveInAddBuffer(hwi, hdrPtrs[i], (uint)hdrSize);
            }
          }
        }
        if (!anyDone) Thread.Sleep(12);
      }

      waveInStop(hwi);
      waveInReset(hwi);
      for (int i = 0; i < bufCount; i++) {
        var hdr = (WAVEHDR)Marshal.PtrToStructure(hdrPtrs[i], typeof(WAVEHDR));
        int n = (int)Math.Min(hdr.dwBytesRecorded, (uint)bufBytes);
        if (n > 0) {
          Marshal.Copy(dataPtrs[i], chunk, 0, n);
          pcm.Write(chunk, 0, n);
          livePcmFs.Write(chunk, 0, n);
        }
        waveInUnprepareHeader(hwi, hdrPtrs[i], (uint)hdrSize);
      }
      livePcmFs.Flush();
      livePcmFs.Dispose();
      livePcmFs = null;

      byte[] rawPcm = pcm.ToArray();
      using (var fs = new FileStream(outPath, FileMode.Create, FileAccess.Write))
      using (var bw = new BinaryWriter(fs)) {
        bw.Write(System.Text.Encoding.ASCII.GetBytes("RIFF"));
        bw.Write((uint)(36 + rawPcm.Length));
        bw.Write(System.Text.Encoding.ASCII.GetBytes("WAVE"));
        bw.Write(System.Text.Encoding.ASCII.GetBytes("fmt "));
        bw.Write((uint)16);
        bw.Write((ushort)1);
        bw.Write((ushort)1);
        bw.Write((uint)sampleRate);
        bw.Write((uint)(sampleRate * 2));
        bw.Write((ushort)2);
        bw.Write((ushort)16);
        bw.Write(System.Text.Encoding.ASCII.GetBytes("data"));
        bw.Write((uint)rawPcm.Length);
        bw.Write(rawPcm);
      }
      Console.WriteLine("SAVED:" + rawPcm.Length);
      Console.Out.Flush();
    } finally {
      if (livePcmFs != null) { try { livePcmFs.Dispose(); } catch {} }
      waveInClose(hwi);
      for (int i = 0; i < bufCount; i++) {
        if (hdrPtrs[i] != IntPtr.Zero) Marshal.FreeHGlobal(hdrPtrs[i]);
        if (dataPtrs[i] != IntPtr.Zero) Marshal.FreeHGlobal(dataPtrs[i]);
      }
    }
  }
}
"@
[AnticWaveRecorder]::Record('$safePath', $devLiteral)
''';
      final proc = await Process.start('powershell', [
        '-NoProfile',
        '-NonInteractive',
        '-WindowStyle',
        'Hidden',
        '-EncodedCommand',
        _encodePsUtf16Le(script),
      ]);
      _recProc = proc;
      _isRecording = true;
      _recorderReady = false;
      final stderrBuf = StringBuffer();
      _stderrSub = const Utf8Decoder(allowMalformed: true)
          .bind(proc.stderr)
          .transform(const LineSplitter())
          .listen((line) {
            if (line.trim().isNotEmpty && stderrBuf.length < 400) {
              stderrBuf.writeln(line.trim());
            }
          });
      _stdoutSub = const Utf8Decoder(allowMalformed: true)
          .bind(proc.stdout)
          .transform(const LineSplitter())
          .listen((line) {
            final t = line.trim();
            if (t == 'READY') {
              _recorderReady = true;
            } else if (t.startsWith('LVL:')) {
              _recorderReady = true;
              final v = double.tryParse(t.substring(4).trim());
              if (v != null) onLevel?.call(v);
            } else if (t.startsWith('ERR:')) {
              final err = t.substring(4).trim();
              _lastCaptureError = err;
              onError?.call(err);
            }
          });
      unawaited(
        proc.exitCode.then((code) {
          if (code != 0 &&
              _lastCaptureError == null &&
              stderrBuf.isNotEmpty) {
            _lastCaptureError =
                'Microphone capture error: ${stderrBuf.toString().trim()}';
          }
        }),
      );
    } else if (Platform.isLinux) {
      final pcmBuf = BytesBuilder(copy: false);
      _linuxPcm = pcmBuf;
      final proc = await Process.start('arecord', [
        '-q',
        '-f',
        'S16_LE',
        '-r',
        '16000',
        '-c',
        '1',
        '-t',
        'raw',
        '-',
      ]);
      _recProc = proc;
      _isRecording = true;
      unawaited(proc.stderr.drain<void>());
      final chunkAccum = <int>[];
      _rawPcmSub = proc.stdout.listen((bytes) {
        pcmBuf.add(bytes);
        chunkAccum.addAll(bytes);
        if (chunkAccum.length >= 2560) {
          onLevel?.call(_computePcm16RmsLevel(chunkAccum));
          chunkAccum.clear();
        }
      });
    }
  }

  /// Returns a non-destructive WAV snapshot of the PCM audio captured so far
  /// during an active recording session (used for live interim Whisper/STT
  /// dictation preview while the user is still speaking).
  Future<Uint8List> snapshotCurrentWavBytes() async {
    if (!_isRecording) return Uint8List(0);
    if (!kIsWeb && Platform.isLinux && _linuxPcm != null) {
      final raw = _linuxPcm!.toBytes();
      if (raw.length < 16000) return Uint8List(0);
      return _wrapPcm16MonoWav(raw);
    }
    final file = _recordingFile;
    if (!kIsWeb && file != null) {
      final pcmFile = File('${file.path}.pcm');
      try {
        if (await pcmFile.exists()) {
          final raw = await pcmFile.readAsBytes();
          if (raw.length >= 16000) {
            return _wrapPcm16MonoWav(raw);
          }
        }
      } catch (_) {}
    }
    return Uint8List(0);
  }

  Future<Uint8List> stopRecording() async {
    if (!_isRecording) return Uint8List(0);
    _isRecording = false;
    final proc = _recProc;
    _recProc = null;
    final file = _recordingFile;
    _recordingFile = null;
    final linuxBuf = _linuxPcm;
    _linuxPcm = null;

    if (proc != null) {
      if (Platform.isWindows) {
        // Give PowerShell a moment to finish initial C# compile if the user
        // clicked Stop right after clicking Record.
        if (!_recorderReady) {
          for (var i = 0; i < 15 && !_recorderReady; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 100));
          }
        }
        // 1. Atomic stop sentinel file (never blocked by PowerShell stdin buffering!)
        final stopFile = file != null ? File('${file.path}.stop') : null;
        if (stopFile != null) {
          try {
            await stopFile.writeAsString('1', flush: true);
          } catch (_) {}
        }
        // 2. Also signal stdin & close cleanly
        try {
          proc.stdin.writeln('stop');
          final flushFut = proc.stdin.flush();
          unawaited(flushFut.catchError((_) {}));
          await flushFut.timeout(const Duration(seconds: 1));
          await proc.stdin.close().timeout(const Duration(seconds: 1));
        } catch (_) {}
        try {
          await proc.exitCode.timeout(const Duration(seconds: 5));
        } catch (_) {
          proc.kill();
        }
        if (stopFile != null) {
          try {
            if (await stopFile.exists()) await stopFile.delete();
          } catch (_) {}
        }
      } else {
        proc.kill(ProcessSignal.sigint);
        await proc.exitCode.timeout(
          const Duration(seconds: 3),
          onTimeout: () {
            proc.kill(ProcessSignal.sigkill);
            return 0;
          },
        );
      }
    }
    await _stdoutSub?.cancel();
    _stdoutSub = null;
    await _stderrSub?.cancel();
    _stderrSub = null;
    await _rawPcmSub?.cancel();
    _rawPcmSub = null;

    if (Platform.isLinux && linuxBuf != null) {
      final raw = linuxBuf.takeBytes();
      if (raw.isEmpty) return Uint8List(0);
      return _wrapPcm16MonoWav(raw);
    }

    if (file != null) {
      final pcmFallback = File('${file.path}.pcm');
      Uint8List resultBytes = Uint8List(0);
      if (await file.exists()) {
        try {
          final b = await file.readAsBytes();
          if (b.length > 44) resultBytes = b;
        } catch (_) {}
        try {
          await file.delete();
        } catch (_) {}
      }
      // Fallback: if PowerShell was killed before writing the final WAV header,
      // recover 100% of the incrementally flushed raw PCM stream!
      if (resultBytes.isEmpty && await pcmFallback.exists()) {
        try {
          final rawPcm = await pcmFallback.readAsBytes();
          if (rawPcm.isNotEmpty) {
            resultBytes = _wrapPcm16MonoWav(rawPcm);
          }
        } catch (_) {}
      }
      try {
        if (await pcmFallback.exists()) await pcmFallback.delete();
      } catch (_) {}
      return resultBytes;
    }
    return Uint8List(0);
  }

  void dispose() {
    unawaited(_stdoutSub?.cancel());
    _stdoutSub = null;
    unawaited(_stderrSub?.cancel());
    _stderrSub = null;
    unawaited(_rawPcmSub?.cancel());
    _rawPcmSub = null;
    _linuxPcm = null;
    _recProc?.kill();
    _recProc = null;
    _isRecording = false;
    _recorderReady = false;
    final f = _recordingFile;
    _recordingFile = null;
    if (f != null) {
      for (final pth in [f.path, '${f.path}.pcm', '${f.path}.stop']) {
        try {
          final tf = File(pth);
          if (tf.existsSync()) tf.deleteSync();
        } catch (_) {}
      }
    }
  }
}

/// Decodes a Base64-encoded UTF-8 string emitted by native Windows speech
/// helpers so accented Latin, Arabic, CJK, and emoji characters are never
/// corrupted by legacy Windows OEM console codepages (CP850/CP437).
String decodeSttUtf8Base64(String b64) {
  final trimmed = b64.trim();
  if (trimmed.isEmpty) return '';
  try {
    return utf8.decode(base64Decode(trimmed), allowMalformed: false);
  } catch (_) {
    try {
      return utf8.decode(base64Decode(trimmed), allowMalformed: true);
    } catch (_) {
      return trimmed;
    }
  }
}

/// Candidate speech hypothesis/final produced by a single language recognizer.
class SttCandidate {
  const SttCandidate({
    required this.lang,
    required this.text,
    required this.confidence,
    required this.wordConfidence,
  });

  final String lang;
  final String text;
  final double confidence;
  final double wordConfidence;
}

/// Confidence-scored multi-recognizer language arbiter for live offline STT.
/// Runs a short competition window when multiple installed OS recognizers
/// listen simultaneously, automatically selects the highest-confidence language
/// (filtering out foreign-language hallucinations and background noise), and
/// cleanly switches languages mid-conversation whenever the user switches.
class MultilingualSttArbiter {
  MultilingualSttArbiter({
    this.activeRecognizerCount = 1,
    Set<String> preferredLangs = const {},
    this.competitionWindow = const Duration(milliseconds: 280),
    this.minFinalScore = 0.12,
    this.minPartialScore = 0.10,
    required this.onPartial,
    required this.onFinal,
  }) : _preferredLangs = {
         for (final l in preferredLangs) l.trim().toLowerCase(),
       };

  int activeRecognizerCount;
  Set<String> _preferredLangs;
  final Duration competitionWindow;
  final double minFinalScore;
  final double minPartialScore;
  final ValueChanged<SttCandidate> onPartial;
  final ValueChanged<SttCandidate> onFinal;

  String? lockedLanguage;
  final Map<String, SttCandidate> _pendingFinals = {};
  Timer? _windowTimer;
  double _bestPartialScore = 0.0;
  String? _bestPartialLang;

  void configure({
    required int recognizerCount,
    required Iterable<String> preferredLangs,
  }) {
    activeRecognizerCount = recognizerCount < 1 ? 1 : recognizerCount;
    _preferredLangs = {
      for (final l in preferredLangs)
        if (l.trim().isNotEmpty) l.trim().toLowerCase(),
    };
  }

  bool _isPreferred(String lang) {
    final norm = lang.trim().toLowerCase();
    if (norm.isEmpty) return false;
    for (final p in _preferredLangs) {
      if (norm == p || norm.startsWith('$p-') || p.startsWith('$norm-')) {
        return true;
      }
    }
    return false;
  }

  double scoreCandidate(SttCandidate c) {
    final base = 0.70 * c.confidence.clamp(0.0, 1.0) +
        0.30 * c.wordConfidence.clamp(0.0, 1.0);
    final prefBonus = _isPreferred(c.lang) ? 0.04 : 0.0;
    final stickyBonus =
        (lockedLanguage != null &&
            c.lang.toLowerCase() == lockedLanguage!.toLowerCase())
        ? 0.03
        : 0.0;
    return base + prefBonus + stickyBonus;
  }

  void addPartial(SttCandidate c) {
    if (c.text.trim().isEmpty) return;
    final s = scoreCandidate(c);
    if (s < minPartialScore) return;
    final sameLang =
        _bestPartialLang != null &&
        c.lang.toLowerCase() == _bestPartialLang!.toLowerCase();
    if (_bestPartialLang == null ||
        sameLang ||
        s >= _bestPartialScore + 0.03) {
      _bestPartialLang = c.lang;
      _bestPartialScore = sameLang ? (s > _bestPartialScore ? s : _bestPartialScore) : s;
      onPartial(c);
    }
  }

  void addFinal(SttCandidate c) {
    if (c.text.trim().isEmpty) return;
    final key = c.lang.toLowerCase();
    final existing = _pendingFinals[key];
    if (existing == null || scoreCandidate(c) >= scoreCandidate(existing)) {
      _pendingFinals[key] = c;
    }
    if (activeRecognizerCount <= 1 ||
        _pendingFinals.length >= activeRecognizerCount) {
      _resolvePending();
    } else {
      _windowTimer ??= Timer(competitionWindow, _resolvePending);
    }
  }

  void flush() {
    _resolvePending();
  }

  void resetUtterance() {
    _windowTimer?.cancel();
    _windowTimer = null;
    _pendingFinals.clear();
    _bestPartialScore = 0.0;
    _bestPartialLang = null;
  }

  void dispose() {
    resetUtterance();
  }

  void _resolvePending() {
    _windowTimer?.cancel();
    _windowTimer = null;
    if (_pendingFinals.isEmpty) return;
    final candidates = _pendingFinals.values.toList();
    _pendingFinals.clear();
    _bestPartialScore = 0.0;
    _bestPartialLang = null;

    SttCandidate? winner;
    var bestScore = -1.0;
    for (final c in candidates) {
      final s = scoreCandidate(c);
      if (s > bestScore) {
        bestScore = s;
        winner = c;
      }
    }
    if (winner != null && bestScore >= minFinalScore) {
      lockedLanguage = winner.lang;
      onFinal(winner);
    }
  }
}

/// Real-time streaming Speech-to-Text + live microphone amplitude monitor on
/// Windows using built-in `System.Speech.Recognition.SpeechRecognitionEngine`.
/// Supports automatic multi-language detection across installed Windows
/// recognizers, strict Base64-UTF8 transport (zero CP850 `?` corruption),
/// live partial words (`SpeechHypothesized`), finalized segments
/// (`SpeechRecognized`), and real microphone amplitude (`AudioLevelUpdated`).
class LiveWindowsSttSession {
  Process? _proc;
  StreamSubscription<String>? _stdoutSub;
  int _gen = 0;
  bool _active = false;
  MultilingualSttArbiter? _arbiter;

  bool get isActive => _active;

  void resetUtterance() {
    _arbiter?.resetUtterance();
  }

  Future<void> start({
    required String languageHint,
    bool autoDetect = true,
    required ValueChanged<double> onLevel,
    required ValueChanged<String> onPartial,
    required ValueChanged<String> onFinal,
    required ValueChanged<String> onError,
    ValueChanged<String>? onLanguageDetected,
  }) async {
    final myGen = ++_gen;
    await stop();
    if (myGen != _gen) return;
    if (kIsWeb) {
      if (!WebSpeechBridge.isSttSupported) {
        onError(
          'Live browser Speech-to-Text is unavailable in this browser. Use Chrome or Edge, or add a Cloud STT provider.',
        );
        return;
      }
      _active = true;
      await WebSpeechBridge.startLiveStt(
        languageHint: autoDetect ? '' : languageHint,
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
    final safeLang = languageHint.trim().replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '');
    final autoFlag = autoDetect ? r'$true' : r'$false';
    final arbiter = MultilingualSttArbiter(
      activeRecognizerCount: 1,
      preferredLangs: {if (safeLang.isNotEmpty) safeLang},
      onPartial: (c) {
        onLanguageDetected?.call(c.lang);
        onPartial(c.text);
      },
      onFinal: (c) {
        onLanguageDetected?.call(c.lang);
        onFinal(c.text);
      },
    );
    _arbiter = arbiter;

    final script = '''
\$ProgressPreference = 'SilentlyContinue'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
Add-Type -ReferencedAssemblies System.Speech -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.Globalization;
using System.Speech.Recognition;
using System.Text;

public class AnticLiveRec {
  private readonly List<SpeechRecognitionEngine> _engines = new List<SpeechRecognitionEngine>();
  private readonly object _outLock = new object();

  private void Emit(string json) {
    lock (_outLock) {
      Console.Out.WriteLine(json);
      Console.Out.Flush();
    }
  }

  private static string ToB64(string s) {
    return Convert.ToBase64String(Encoding.UTF8.GetBytes(s ?? ""));
  }

  private static double AvgWordConfidence(RecognitionResult res) {
    if (res == null || res.Words == null || res.Words.Count == 0) {
      return res != null ? res.Confidence : 0.0;
    }
    double sum = 0.0;
    for (int i = 0; i < res.Words.Count; i++) {
      sum += res.Words[i].Confidence;
    }
    return sum / res.Words.Count;
  }

  public void Start(string langHint, bool autoDetect) {
    var installed = SpeechRecognitionEngine.InstalledRecognizers();
    var chosen = new List<RecognizerInfo>();
    var preferred = new List<string>();
    var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);

    Action<RecognizerInfo, bool> addRec = (ri, isPref) => {
      if (ri == null) return;
      string name = ri.Culture.Name;
      if (isPref && !preferred.Contains(name)) preferred.Add(name);
      if (seen.Add(name) && chosen.Count < 4) chosen.Add(ri);
    };

    if (!string.IsNullOrEmpty(langHint)) {
      foreach (var r in installed) {
        if (r.Culture.Name.StartsWith(langHint, StringComparison.OrdinalIgnoreCase)) {
          addRec(r, true);
          break;
        }
      }
    }

    if (autoDetect) {
      string uiName = CultureInfo.CurrentUICulture.Name;
      foreach (var r in installed) {
        if (r.Culture.Name.Equals(uiName, StringComparison.OrdinalIgnoreCase) ||
            r.Culture.TwoLetterISOLanguageName.Equals(CultureInfo.CurrentUICulture.TwoLetterISOLanguageName, StringComparison.OrdinalIgnoreCase)) {
          addRec(r, true);
          break;
        }
      }
      foreach (var r in installed) {
        if (r.Culture.TwoLetterISOLanguageName.Equals("en", StringComparison.OrdinalIgnoreCase)) {
          addRec(r, true);
          break;
        }
      }
      foreach (var r in installed) {
        addRec(r, false);
      }
    } else if (chosen.Count == 0 && installed.Count > 0) {
      addRec(installed[0], true);
    }

    var activeLangs = new List<string>();
    for (int idx = 0; idx < chosen.Count; idx++) {
      var ri = chosen[idx];
      try {
        var eng = new SpeechRecognitionEngine(ri.Culture);
        eng.LoadGrammar(new DictationGrammar());
        eng.SetInputToDefaultAudioDevice();
        string lang = ri.Culture.Name;
        if (idx == 0) {
          eng.AudioLevelUpdated += (s, e) => {
            Emit("{\\"event\\":\\"level\\",\\"level\\":" + e.AudioLevel + "}");
          };
        }
        eng.SpeechHypothesized += (s, e) => {
          if (e.Result != null && !string.IsNullOrEmpty(e.Result.Text)) {
            double c = e.Result.Confidence;
            double wc = AvgWordConfidence(e.Result);
            Emit("{\\"event\\":\\"partial\\",\\"lang\\":\\"" + lang + "\\",\\"conf\\":" +
              c.ToString("0.000", CultureInfo.InvariantCulture) + ",\\"wconf\\":" +
              wc.ToString("0.000", CultureInfo.InvariantCulture) + ",\\"textB64\\":\\"" +
              ToB64(e.Result.Text) + "\\"}");
          }
        };
        eng.SpeechRecognized += (s, e) => {
          if (e.Result != null && !string.IsNullOrEmpty(e.Result.Text)) {
            double c = e.Result.Confidence;
            double wc = AvgWordConfidence(e.Result);
            Emit("{\\"event\\":\\"final\\",\\"lang\\":\\"" + lang + "\\",\\"conf\\":" +
              c.ToString("0.000", CultureInfo.InvariantCulture) + ",\\"wconf\\":" +
              wc.ToString("0.000", CultureInfo.InvariantCulture) + ",\\"textB64\\":\\"" +
              ToB64(e.Result.Text) + "\\"}");
          }
        };
        eng.RecognizeAsync(RecognizeMode.Multiple);
        _engines.Add(eng);
        activeLangs.Add(lang);
      } catch {
        // Ignore an individual pack that fails to initialize when others succeed.
      }
    }

    if (_engines.Count == 0) {
      throw new InvalidOperationException("No Windows Speech Recognition engine could start on the default microphone.");
    }

    var langsJson = new StringBuilder("[");
    for (int i = 0; i < activeLangs.Count; i++) {
      if (i > 0) langsJson.Append(",");
      langsJson.Append("\\"").Append(activeLangs[i]).Append("\\"");
    }
    langsJson.Append("]");

    var prefJson = new StringBuilder("[");
    for (int i = 0; i < preferred.Count; i++) {
      if (i > 0) prefJson.Append(",");
      prefJson.Append("\\"").Append(preferred[i]).Append("\\"");
    }
    prefJson.Append("]");

    Emit("{\\"event\\":\\"ready\\",\\"langs\\":" + langsJson.ToString() + ",\\"preferred\\":" + prefJson.ToString() + "}");
  }

  public void Stop() {
    foreach (var eng in _engines) {
      try {
        eng.RecognizeAsyncCancel();
        eng.Dispose();
      } catch {}
    }
    _engines.Clear();
  }
}
"@
try {
  \$rec = New-Object AnticLiveRec
  \$rec.Start('$safeLang', $autoFlag)
  [Console]::In.ReadLine() | Out-Null
  \$rec.Stop()
} catch {
  \$b64 = [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes(\$_.Exception.Message))
  [Console]::Out.WriteLine("{`"event`":`"error`",`"messageB64`":`"\$b64`"}")
  [Console]::Out.Flush()
}
''';

    final proc = await Process.start('powershell', [
      '-NoProfile',
      '-NonInteractive',
      '-EncodedCommand',
      _encodePsUtf16Le(script),
    ]);
    if (myGen != _gen) {
      try {
        proc.kill();
      } catch (_) {}
      return;
    }
    _proc = proc;
    _active = true;
    unawaited(proc.stderr.drain<void>());

    _stdoutSub = proc.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .listen(
          (line) {
          final t = line.trim();
          if (!t.startsWith('{')) return;
          try {
            final map = jsonDecode(t) as Map<String, dynamic>;
            final ev = map['event']?.toString();
            if (ev == 'ready') {
              final langs = (map['langs'] as List<dynamic>? ?? const [])
                  .map((e) => e.toString())
                  .toList();
              final prefs = (map['preferred'] as List<dynamic>? ?? const [])
                  .map((e) => e.toString())
                  .toList();
              arbiter.configure(
                recognizerCount: langs.length,
                preferredLangs: prefs,
              );
            } else if (ev == 'level') {
              final raw = (map['level'] as num?)?.toDouble() ?? 0.0;
              onLevel((raw / 100.0).clamp(0.0, 1.0));
            } else if (ev == 'partial' || ev == 'final') {
              final b64 = map['textB64']?.toString() ?? '';
              final text = b64.isNotEmpty
                  ? decodeSttUtf8Base64(b64)
                  : (map['text']?.toString() ?? '');
              final lang = map['lang']?.toString() ?? '';
              final conf = (map['conf'] as num?)?.toDouble() ?? 0.5;
              final wconf = (map['wconf'] as num?)?.toDouble() ?? conf;
              final cand = SttCandidate(
                lang: lang,
                text: text.trim(),
                confidence: conf,
                wordConfidence: wconf,
              );
              if (ev == 'partial') {
                arbiter.addPartial(cand);
              } else {
                arbiter.addFinal(cand);
              }
            } else if (ev == 'error') {
              final b64 = map['messageB64']?.toString() ?? '';
              final msg = b64.isNotEmpty
                  ? decodeSttUtf8Base64(b64)
                  : (map['message']?.toString() ?? 'Live STT error');
              onError(msg);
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
    _gen++;
    _arbiter?.flush();
    _arbiter?.dispose();
    _arbiter = null;
    _active = false;
    await _stdoutSub?.cancel();
    _stdoutSub = null;
    if (kIsWeb) {
      await WebSpeechBridge.stopLiveStt();
      return;
    }
    final proc = _proc;
    _proc = null;
    if (proc != null) {
      try {
        proc.stdin.writeln('stop');
        final flushFut = proc.stdin.flush();
        unawaited(flushFut.catchError((_) {}));
        await flushFut.timeout(const Duration(seconds: 1));
        await proc.exitCode.timeout(const Duration(seconds: 2));
      } catch (_) {
        proc.kill();
      }
    }
  }
}
