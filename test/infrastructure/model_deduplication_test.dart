import 'dart:io';

import 'package:antic/application/model/model_hub_controller.dart';
import 'package:antic/application/providers.dart';
import 'package:antic/domain/model/model_blob_store.dart';
import 'package:antic/domain/model/model_entities.dart';
import 'package:antic/domain/model/model_types.dart';
import 'package:antic/domain/workspace/deployment.dart';
import 'package:antic/domain/workspace/workspace.dart';
import 'package:antic/infrastructure/model/drift_model_repository.dart';
import 'package:antic/infrastructure/persistence/app_database.dart';
import 'package:antic/infrastructure/workspace/drift_workspace_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

Workspace _ws({
  required String id,
  required String name,
  required DeploymentType deployment,
  required String location,
}) => Workspace(
  id: id,
  name: name,
  deployment: deployment,
  location: location,
  status: ConnectionStatus.ready,
  createdAt: DateTime(2026),
  lastUsedAt: DateTime(2026),
);

void main() {
  late AppDatabase db;
  late DriftModelRepository modelRepo;
  late DriftWorkspaceRepository wsRepo;
  late Directory tempDir;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    modelRepo = DriftModelRepository(db);
    wsRepo = DriftWorkspaceRepository(db);
    tempDir = await Directory.systemTemp.createTemp('antic_dedup_test_');
  });

  tearDown(() async {
    await db.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('Host-scoped Model Deduplication & Reference-Counted Deletion', () {
    test('WorkspaceHostId groups local workspaces together and isolates remote/cloud hosts', () {
      final localA = _ws(
        id: 'ws-a',
        name: 'A',
        deployment: DeploymentType.local,
        location: p.join(tempDir.path, 'A'),
      );
      final localB = _ws(
        id: 'ws-b',
        name: 'B',
        deployment: DeploymentType.local,
        location: p.join(tempDir.path, 'B'),
      );
      final remote = _ws(
        id: 'ws-r',
        name: 'Remote',
        deployment: DeploymentType.custom,
        location: 'https://gpu.example.com/ws-1',
      );
      final cloud = _ws(
        id: 'ws-c',
        name: 'Cloud',
        deployment: DeploymentType.cloud,
        location: 'eu-west-1/org-1',
      );

      expect(WorkspaceHostId.shareSameHost(localA, localB), isTrue);
      expect(WorkspaceHostId.shareSameHost(localA, remote), isFalse);
      expect(WorkspaceHostId.shareSameHost(localA, cloud), isFalse);
      expect(WorkspaceHostId.shareSameHost(remote, cloud), isFalse);
    });

    test('Same-host download deduplicates without re-downloading, and ref-count protects shared file on delete', () async {
      final wsA = _ws(
        id: 'ws-a',
        name: 'Alpha',
        deployment: DeploymentType.local,
        location: p.join(tempDir.path, 'Alpha'),
      );
      final wsB = _ws(
        id: 'ws-b',
        name: 'Beta',
        deployment: DeploymentType.local,
        location: p.join(tempDir.path, 'Beta'),
      );
      await wsRepo.save(wsA);
      await wsRepo.save(wsB);

      // Existing downloaded model file on host owned by Workspace A
      final blobFile = File(p.join(tempDir.path, 'shared_model.gguf'));
      await blobFile.writeAsBytes(const [1, 2, 3, 4, 5, 6]);

      final modelA = WorkspaceModel(
        id: 'm-a',
        workspaceId: wsA.id,
        name: 'Llama-3.2-3B-Q4_K_M.gguf',
        modelIdentifier: 'Llama-3.2-3B-Q4_K_M.gguf',
        variant: 'Llama-3.2-3B-Q4_K_M.gguf',
        category: ModelCategory.localArtifact,
        source: ModelAcquisitionSource.huggingFace,
        format: ModelFormat.gguf,
        sourceRepo: 'bartowski/Llama-3.2-3B-Instruct-GGUF',
        localPath: blobFile.path,
        checksumSha256: 'abc123def456',
        createdAt: DateTime(2026),
      );
      await modelRepo.saveModel(modelA);

      // Mock HTTP server that MUST NOT be hit because Workspace B deduplicates
      var httpHits = 0;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      server.listen((req) async {
        httpHits++;
        req.response.statusCode = 500;
        await req.response.close();
      });

      final container = ProviderContainer(
        overrides: [
          modelRepositoryProvider.overrideWithValue(modelRepo),
          workspaceRepositoryProvider.overrideWithValue(wsRepo),
        ],
      );
      addTearDown(container.dispose);

      // Trigger download in Workspace B for the same repo + variant
      final ctrlB = container.read(modelHubControllerProvider(wsB.id).notifier);
      await ctrlB.startArtifactDownload(
        workspace: wsB,
        source: ModelAcquisitionSource.huggingFace,
        repoId: 'bartowski/Llama-3.2-3B-Instruct-GGUF',
        modelName: 'Llama-3.2-3B-Q4_K_M.gguf',
        variant: 'Llama-3.2-3B-Q4_K_M.gguf',
        format: ModelFormat.gguf,
        quantization: 'Q4_K_M',
        downloadUrl: 'http://127.0.0.1:${server.port}/model.gguf',
        targetDirectory: p.join(tempDir.path, 'Beta', 'models'),
        expectedSha256: 'abc123def456',
      );

      expect(httpHits, 0);
      final modelsB = await modelRepo.listModels(wsB.id);
      expect(modelsB.length, 1);
      expect(modelsB.first.localPath, blobFile.path);
      expect(modelsB.first.validationNotes, contains('Deduplicated'));

      // Delete from Workspace A: file MUST stay on disk because Workspace B still references it
      final ctrlA = container.read(modelHubControllerProvider(wsA.id).notifier);
      final msgA = await ctrlA.deleteModelAndFiles(modelA);
      expect(msgA, contains('1 other workspace'));
      expect(blobFile.existsSync(), isTrue);

      // Delete from Workspace B: 0 remaining references -> file MUST be deleted from disk
      final msgB = await ctrlB.deleteModelAndFiles(modelsB.first);
      expect(msgB, contains('0 remaining references'));
      expect(blobFile.existsSync(), isFalse);
    });
  });
}
