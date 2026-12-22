import 'dart:io';

import 'package:antic/application/workspace/workspace_service.dart';
import 'package:antic/domain/workspace/deployment.dart';
import 'package:antic/domain/workspace/remote_workspace_gateway.dart';
import 'package:antic/domain/workspace/workspace_manifest.dart';
import 'package:antic/infrastructure/persistence/app_database.dart';
import 'package:antic/infrastructure/workspace/drift_workspace_repository.dart';
import 'package:antic/infrastructure/workspace/http_remote_workspace_gateway.dart';
import 'package:antic/infrastructure/workspace/local_workspace_storage_io.dart';
import 'package:antic/infrastructure/workspace/ssh_workspace_provisioner_stub.dart';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory temp;

  setUp(() async => temp = await Directory.systemTemp.createTemp('antic_test'));
  tearDown(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  WorkspaceService service(AppDatabase db) => WorkspaceService(
    repository: DriftWorkspaceRepository(db),
    localStorage: IoLocalWorkspaceStorage(
      rootProvider: () async => Directory(p.join(temp.path, 'Workspaces')),
    ),
    // Port 9 (discard) on loopback: guaranteed to fail fast.
    remote: HttpRemoteWorkspaceGateway(
      Dio(BaseOptions(connectTimeout: const Duration(seconds: 2))),
    ),
    sshProvisioner: const UnimplementedSshWorkspaceProvisioner(),
  );

  test('local workspace persists across restarts with a manifest', () async {
    final dbFile = File(p.join(temp.path, 'registry.sqlite'));

    var db = AppDatabase(NativeDatabase(dbFile));
    final created = await service(db).create(
      const CreateWorkspaceRequest(
        name: 'Nexwise',
        deployment: DeploymentType.local,
        description: 'Primary lab',
      ),
    );
    await db.close();

    expect(
      File(p.join(created.location, WorkspaceManifest.fileName)).existsSync(),
      isTrue,
    );

    // "Restart": reopen the database file.
    db = AppDatabase(NativeDatabase(dbFile));
    final page = await service(db).fetchPage();
    expect(page.items.single.name, 'Nexwise');
    expect(page.items.single.description, 'Primary lab');
    expect(page.items.single.status, ConnectionStatus.ready);

    // Folder removed outside the app -> reported as missing.
    await Directory(created.location).delete(recursive: true);
    final after = await service(db).fetchPage();
    expect(after.items.single.status, ConnectionStatus.missing);
    await db.close();
  });

  test('duplicate local location is rejected', () async {
    final db = AppDatabase(NativeDatabase.memory());
    const req = CreateWorkspaceRequest(
      name: 'Dup',
      deployment: DeploymentType.local,
    );
    await service(db).create(req);
    await expectLater(
      service(db).create(req),
      throwsA(isA<WorkspaceValidationException>()),
    );
    await db.close();
  });

  test('discoverRemoteWorkspaces never fakes success when unreachable', () async {
    final db = AppDatabase(NativeDatabase.memory());
    await expectLater(
      service(db).discoverRemoteWorkspaces(
        serverOrInvitation: 'http://127.0.0.1:9',
        credential: 'test-token',
      ),
      throwsA(
        isA<RemoteWorkspaceException>().having(
          (e) => e.kind,
          'kind',
          RemoteFailureKind.unreachable,
        ),
      ),
    );
    expect((await service(db).fetchPage()).items, isEmpty);
    await db.close();
  });

  test('bare invitation codes are rejected while no cloud exists', () {
    expect(
      () => parseInvitation('ABCD-1234'),
      throwsA(
        isA<RemoteWorkspaceException>().having(
          (e) => e.kind,
          'kind',
          RemoteFailureKind.unavailable,
        ),
      ),
    );
    final parsed = parseInvitation('https://lab.example.com:8443/antic/invite/XYZ9');
    expect(parsed.code, 'XYZ9');
    expect(parsed.endpoint.toString(), 'https://lab.example.com:8443/antic');
  });

  test('update modifies workspace name, description, and local manifest', () async {
    final db = AppDatabase(NativeDatabase.memory());
    final svc = service(db);
    final created = await svc.create(
      const CreateWorkspaceRequest(
        name: 'Alpha',
        deployment: DeploymentType.local,
      ),
    );
    final updated = await svc.update(
      UpdateWorkspaceRequest(
        id: created.id,
        name: 'Alpha Prime',
        description: 'Renamed workspace',
      ),
    );
    expect(updated.name, 'Alpha Prime');
    expect(updated.description, 'Renamed workspace');
    final manifestJson = File(
      p.join(created.location, WorkspaceManifest.fileName),
    ).readAsStringSync();
    expect(manifestJson, contains('Alpha Prime'));
    expect(manifestJson, contains('Renamed workspace'));
    await db.close();
  });

  test('delete removes workspace and optionally deletes local folder', () async {
    final db = AppDatabase(NativeDatabase.memory());
    final svc = service(db);
    final a = await svc.create(
      const CreateWorkspaceRequest(name: 'KeepFiles', deployment: DeploymentType.local),
    );
    final b = await svc.create(
      const CreateWorkspaceRequest(name: 'DropFiles', deployment: DeploymentType.local),
    );

    // Add a user file to KeepFiles so it is not treated as empty boilerplate.
    File(p.join(a.location, 'user_notes.txt')).writeAsStringSync('keep');
    await svc.delete(a.id, deleteLocalFiles: false);
    expect(await svc.findById(a.id), isNull);
    expect(Directory(a.location).existsSync(), isTrue);

    await svc.delete(b.id, deleteLocalFiles: true);
    expect(await svc.findById(b.id), isNull);
    expect(Directory(b.location).existsSync(), isFalse);
    await db.close();
  });

  test('changing a local workspace folder moves files and removes old folder', () async {
    final db = AppDatabase(NativeDatabase.memory());
    final svc = service(db);
    final created = await svc.create(
      const CreateWorkspaceRequest(
        name: 'Movable',
        deployment: DeploymentType.local,
      ),
    );
    final oldDir = created.location;
    final extraFile = File(p.join(oldDir, 'notes.txt'))
      ..writeAsStringSync('keep me');
    expect(extraFile.existsSync(), isTrue);

    final newDir = p.join(temp.path, 'Relocated', 'MovableMoved');
    final moved = await svc.update(
      UpdateWorkspaceRequest(
        id: created.id,
        name: 'Movable Moved',
        localLocation: newDir,
      ),
    );

    expect(moved.location, newDir);
    expect(moved.status, ConnectionStatus.ready);
    expect(Directory(oldDir).existsSync(), isFalse);
    expect(File(p.join(newDir, 'notes.txt')).readAsStringSync(), 'keep me');
    expect(
      File(p.join(newDir, WorkspaceManifest.fileName)).readAsStringSync(),
      contains('Movable Moved'),
    );
    await db.close();
  });

  test('connecting multiple workspaces on the same server preserves all of them without overwriting', () async {
    final db = AppDatabase(NativeDatabase.memory());
    final svc = service(db);
    final endpoint = Uri.parse('https://antic.nex-wise.com');

    final ws1 = await svc.connectSelectedWorkspace(
      RemoteWorkspaceInfo(
        id: 'ws-alpha',
        name: 'test on server',
        endpoint: endpoint,
      ),
    );
    final ws2 = await svc.connectSelectedWorkspace(
      RemoteWorkspaceInfo(
        id: 'ws-beta',
        name: 'Testing',
        endpoint: endpoint,
      ),
    );

    expect(ws1.id, 'ws-alpha');
    expect(ws2.id, 'ws-beta');
    final page = await svc.fetchPage(limit: 20);
    expect(page.items.length, 2);
    expect(page.items.map((w) => w.id).toSet(), {'ws-alpha', 'ws-beta'});
    expect(page.items.map((w) => w.name).toSet(), {'test on server', 'Testing'});

    // Updating both workspaces to a new server URL must also succeed without conflict
    final next1 = await svc.update(
      UpdateWorkspaceRequest(
        id: ws1.id,
        name: ws1.name,
        serverAddress: 'https://new.nex-wise.com',
      ),
    );
    final next2 = await svc.update(
      UpdateWorkspaceRequest(
        id: ws2.id,
        name: ws2.name,
        serverAddress: 'https://new.nex-wise.com',
      ),
    );
    expect(next1.location, 'new.nex-wise.com');
    expect(next2.location, 'new.nex-wise.com');
    await db.close();
  });
}
