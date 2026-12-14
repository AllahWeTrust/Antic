import 'dart:io';

import 'package:antic/application/workspace/workspace_service.dart';
import 'package:antic/domain/workspace/deployment.dart';
import 'package:antic/domain/workspace/remote_workspace_gateway.dart';
import 'package:antic/domain/workspace/workspace_manifest.dart';
import 'package:antic/infrastructure/persistence/app_database.dart';
import 'package:antic/infrastructure/workspace/drift_workspace_repository.dart';
import 'package:antic/infrastructure/workspace/http_remote_workspace_gateway.dart';
import 'package:antic/infrastructure/workspace/local_workspace_storage_io.dart';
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

  test('connect never fakes success when the server is unreachable', () async {
    final db = AppDatabase(NativeDatabase.memory());
    await expectLater(
      service(db).connect('http://127.0.0.1:9'),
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
}
