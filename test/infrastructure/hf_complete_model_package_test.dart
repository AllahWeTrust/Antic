import 'dart:convert';
import 'dart:io';

import 'package:antic/domain/model/model_entities.dart';
import 'package:antic/domain/model/model_types.dart';
import 'package:antic/domain/workspace/deployment.dart';
import 'package:antic/domain/workspace/workspace.dart';
import 'package:antic/infrastructure/model/model_acquisition_service.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

RemoteModelArtifact _file(
  String path, {
  int size = 1024,
  ModelFormat format = ModelFormat.other,
  String quant = '',
  String sha = '',
  String url = '',
}) => RemoteModelArtifact(
  name: path.contains('/') ? path.split('/').last : path,
  path: path,
  downloadUrl: url.isNotEmpty
      ? url
      : 'https://huggingface.co/test/repo/resolve/main/$path',
  sizeBytes: size,
  format: format,
  quantization: quant,
  sha256: sha,
);

void main() {
  test('Qwen/Qwen3.5-4B sharded safetensors resolves complete package (shards + index + tokenizer/config, excludes docs)', () {
    final files = [
      _file(
        'model.safetensors-00001-of-00002.safetensors',
        size: 5325759447,
        format: ModelFormat.safetensors,
      ),
      _file(
        'model.safetensors-00002-of-00002.safetensors',
        size: 3994319585,
        format: ModelFormat.safetensors,
      ),
      _file('model.safetensors.index.json', size: 32000),
      _file('config.json', size: 1200),
      _file('generation_config.json', size: 420),
      _file('tokenizer.json', size: 12800000),
      _file('tokenizer_config.json', size: 4800),
      _file('vocab.json', size: 2800000),
      _file('merges.txt', size: 1600000),
      _file('chat_template.jinja', size: 2500),
      _file('README.md', size: 14000),
      _file('LICENSE', size: 11000),
      _file('assets/preview.png', size: 250000),
    ];

    final pkg = ModelAcquisitionService.resolveCompleteModelPackage(
      files,
      repoId: 'Qwen/Qwen3.5-4B',
    );

    expect(pkg.officialRepoUrl, 'https://huggingface.co/Qwen/Qwen3.5-4B');
    expect(pkg.packageFormatLabel, 'Sharded Safetensors');
    expect(pkg.detectedFormat, ModelFormat.safetensors);
    expect(pkg.isSharded, isTrue);
    expect(pkg.shardCount, 2);
    expect(pkg.shardIndexFiles.length, 1);
    expect(pkg.requiredFiles.length, 10);
    expect(pkg.optionalFiles.length, 3); // README, LICENSE, assets/preview.png
    expect(
      pkg.requiredFiles.map((f) => f.path),
      containsAll([
        'model.safetensors-00001-of-00002.safetensors',
        'model.safetensors-00002-of-00002.safetensors',
        'model.safetensors.index.json',
        'config.json',
        'generation_config.json',
        'tokenizer.json',
        'tokenizer_config.json',
        'vocab.json',
        'merges.txt',
        'chat_template.jinja',
      ]),
    );
    expect(pkg.requiredFiles.map((f) => f.path), isNot(contains('README.md')));
    expect(pkg.totalRequiredBytes, greaterThan(8 * 1024 * 1024 * 1024));
  });

  test('Single-file GGUF repository selects recommended Q4_K_M quantization + mmproj without downloading all quants', () {
    final files = [
      _file('Qwen3.5-4B-Q2_K.gguf', size: 1800000000, format: ModelFormat.gguf, quant: 'Q2_K'),
      _file('Qwen3.5-4B-Q4_K_M.gguf', size: 2900000000, format: ModelFormat.gguf, quant: 'Q4_K_M'),
      _file('Qwen3.5-4B-Q8_0.gguf', size: 4600000000, format: ModelFormat.gguf, quant: 'Q8_0'),
      _file('mmproj-F16.gguf', size: 650000000, format: ModelFormat.gguf, quant: 'F16'),
      _file('README.md', size: 5000),
    ];

    final pkg = ModelAcquisitionService.resolveCompleteModelPackage(
      files,
      repoId: 'unsloth/Qwen3.5-4B-GGUF',
    );

    expect(pkg.detectedFormat, ModelFormat.gguf);
    expect(pkg.packageFormatLabel, contains('GGUF'));
    expect(
      pkg.requiredFiles.map((f) => f.path),
      containsAll(['Qwen3.5-4B-Q4_K_M.gguf', 'mmproj-F16.gguf']),
    );
    expect(pkg.requiredFiles.map((f) => f.path), isNot(contains('Qwen3.5-4B-Q8_0.gguf')));
  });

  test('Single-file Safetensors model detects single-file package and includes config/tokenizer', () {
    final files = [
      _file('model.safetensors', size: 1200000000, format: ModelFormat.safetensors),
      _file('config.json', size: 900),
      _file('tokenizer.json', size: 4000000),
      _file('README.md', size: 3000),
    ];

    final pkg = ModelAcquisitionService.resolveCompleteModelPackage(
      files,
      repoId: 'org/tiny-llm-1b',
    );

    expect(pkg.packageFormatLabel, 'Single-file Safetensors');
    expect(pkg.isSharded, isFalse);
    expect(pkg.shardCount, 1);
    expect(pkg.requiredFiles.length, 3);
  });

  test('Actual multi-file download preserves subdirectories and verifies SHA-256 checksums', () async {
    final tempDir = await Directory.systemTemp.createTemp('antic_hf_dl_test_');
    addTearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    final fileContents = <String, List<int>>{
      'model.safetensors-00001-of-00002.safetensors': utf8.encode('SHARD-1-DATA'),
      'model.safetensors-00002-of-00002.safetensors': utf8.encode('SHARD-2-DATA'),
      'config.json': utf8.encode('{"architectures":["Qwen3_5ForConditionalGeneration"]}'),
      'sub/tokenizer.json': utf8.encode('{"version":"1.0"}'),
    };

    final server = await HttpServer.bind('127.0.0.1', 0);
    addTearDown(() => server.close(force: true));
    server.listen((req) async {
      final key = req.uri.path.replaceFirst(RegExp(r'^/+'), '');
      final bytes = fileContents[key];
      if (bytes == null) {
        req.response.statusCode = HttpStatus.notFound;
        await req.response.close();
        return;
      }
      req.response.statusCode = HttpStatus.ok;
      req.response.headers.contentLength = bytes.length;
      req.response.add(bytes);
      await req.response.close();
    });

    final base = 'http://127.0.0.1:${server.port}';
    final acq = ModelAcquisitionService(Dio());
    final ws = Workspace(
      id: 'ws-test',
      name: 'Test',
      deployment: DeploymentType.local,
      location: tempDir.path,
      status: ConnectionStatus.ready,
      createdAt: DateTime.now(),
      lastUsedAt: DateTime.now(),
    );

    for (final entry in fileContents.entries) {
      final hash = sha256.convert(entry.value).toString();
      final task = ModelDownloadTask(
        id: 'dl-${entry.key}',
        workspaceId: ws.id,
        source: ModelAcquisitionSource.huggingFace,
        repoId: 'Qwen/Qwen3.5-4B',
        modelName: entry.key.split('/').last,
        variant: entry.key,
        format: ModelFormat.safetensors,
        downloadUrl: '$base/${entry.key}',
        targetDirectory: p.join(tempDir.path, 'Qwen__Qwen3.5-4B'),
        totalBytes: entry.value.length,
        expectedSha256: hash,
      );
      ModelDownloadTask latest = task;
      final saved = await acq.downloadArtifact(
        workspace: ws,
        task: task,
        onUpdate: (fn) => latest = fn(latest),
      );
      expect(saved, isNotNull);
      expect(File(saved!).existsSync(), isTrue);
      expect(latest.verifiedChecksum, isTrue);
      expect(latest.status, DownloadStatus.completed);
    }

    // Verify subdirectory structure was preserved
    expect(
      File(p.join(tempDir.path, 'Qwen__Qwen3.5-4B', 'sub', 'tokenizer.json'))
          .existsSync(),
      isTrue,
    );
  });
}
