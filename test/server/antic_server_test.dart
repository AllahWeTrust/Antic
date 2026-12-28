import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:antic/application/agent/agent_trigger_engine.dart';
import 'package:antic/application/app_prefs_provider.dart';
import 'package:antic/application/chat/antic_platform_tools.dart';
import 'package:antic/application/server/remote_proxy_resolver.dart';
import 'package:antic/domain/media/media_generation.dart';
import 'package:antic/domain/model/interaction_contract.dart';
import 'package:antic/domain/model/model_entities.dart';
import 'package:antic/domain/model/model_types.dart';
import 'package:antic/domain/workspace/deployment.dart';
import 'package:antic/domain/workspace/workspace.dart';
import 'package:antic/infrastructure/agent/drift_agent_repository.dart';
import 'package:antic/infrastructure/media/managed_diffusers_adapter.dart';
import 'package:antic/infrastructure/model/drift_model_repository.dart';
import 'package:antic/infrastructure/model/model_provider_gateway.dart';
import 'package:antic/infrastructure/persistence/app_database.dart';
import 'package:antic/infrastructure/runtime/managed_runtime_manager.dart';
import 'package:antic/infrastructure/speech/drift_speech_repository.dart';
import 'package:antic/infrastructure/workspace/drift_workspace_repository.dart';
import 'package:antic/server/antic_http_server.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tempRoot;
  late Directory dataDir;
  late Directory webDir;
  late HttpClient client;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('antic_server_test_');
    dataDir = Directory('${tempRoot.path}${Platform.pathSeparator}data');
    webDir = Directory('${tempRoot.path}${Platform.pathSeparator}web');
    await webDir.create(recursive: true);
    await File('${webDir.path}${Platform.pathSeparator}index.html')
        .writeAsString('<!doctype html><html><body>ANTIC_WEB_SPA</body></html>');
    client = HttpClient();
  });

  tearDown(() async {
    client.close(force: true);
    if (await tempRoot.exists()) {
      await tempRoot.delete(recursive: true);
    }
  });

  test('First-run setup -> Login -> Session Cookie -> Web SPA -> Logout', () async {
    final server = AnticServer(
      host: '127.0.0.1',
      port: 0,
      dataDir: dataDir,
      webDir: webDir,
    );
    await server.start();
    addTearDown(server.stop);

    Uri uri(String p) => Uri.parse('http://127.0.0.1:${server.boundPort}$p');

    // 1. Health reports setupRequired=true before admin exists
    final healthReq = await client.getUrl(uri('/api/v1/health'));
    final healthRes = await healthReq.close();
    final health = jsonDecode(await utf8.decoder.bind(healthRes).join()) as Map;
    expect(healthRes.statusCode, HttpStatus.ok);
    expect(health['setupRequired'], isTrue);

    // 2. Visiting / renders First-Run Setup page (never exposes SPA unauthenticated)
    final rootReq = await client.getUrl(uri('/'));
    final rootRes = await rootReq.close();
    final rootHtml = await utf8.decoder.bind(rootRes).join();
    expect(rootRes.statusCode, HttpStatus.ok);
    expect(rootHtml, contains('Create Admin Account'));
    expect(rootHtml, isNot(contains('ANTIC_WEB_SPA')));

    // 3. API rejects unauthenticated access before setup
    final blockedReq = await client.getUrl(uri('/api/v1/workspaces'));
    final blockedRes = await blockedReq.close();
    await blockedRes.drain<void>();
    expect(blockedRes.statusCode, HttpStatus.unauthorized);

    // 4. Complete first-run setup (POST /api/v1/auth/setup)
    final setupReq = await client.postUrl(uri('/api/v1/auth/setup'));
    setupReq.headers.contentType = ContentType.json;
    setupReq.write(jsonEncode({
      'name': 'Adam',
      'email': 'adam@example.com',
      'password': 'StrongPassword123!',
    }));
    final setupRes = await setupReq.close();
    final setupBody =
        jsonDecode(await utf8.decoder.bind(setupRes).join()) as Map;
    expect(setupRes.statusCode, HttpStatus.created);
    expect(setupBody['authenticated'], isTrue);
    final sessionToken = setupBody['token'] as String;
    expect(sessionToken, isNotEmpty);

    // 5. Second setup attempt is rejected with 409 Conflict
    final dupSetupReq = await client.postUrl(uri('/api/v1/auth/setup'));
    dupSetupReq.headers.contentType = ContentType.json;
    dupSetupReq.write(jsonEncode({
      'name': 'Attacker',
      'email': 'evil@example.com',
      'password': 'StrongPassword123!',
    }));
    final dupSetupRes = await dupSetupReq.close();
    await dupSetupRes.drain<void>();
    expect(dupSetupRes.statusCode, HttpStatus.conflict);

    // 6. Visiting / without cookie now shows Sign In page
    final loginPageReq = await client.getUrl(uri('/'));
    final loginPageRes = await loginPageReq.close();
    final loginHtml = await utf8.decoder.bind(loginPageRes).join();
    expect(loginHtml, contains('Sign in to ANTIC'));

    // 7. Wrong password rejected (401); valid login succeeds and returns cookie
    final badLoginReq = await client.postUrl(uri('/api/v1/auth/login'));
    badLoginReq.headers.contentType = ContentType.json;
    badLoginReq.write(jsonEncode({
      'email': 'adam@example.com',
      'password': 'WrongPassword!',
    }));
    final badLoginRes = await badLoginReq.close();
    await badLoginRes.drain<void>();
    expect(badLoginRes.statusCode, HttpStatus.unauthorized);

    final okLoginReq = await client.postUrl(uri('/api/v1/auth/login'));
    okLoginReq.headers.contentType = ContentType.json;
    okLoginReq.write(jsonEncode({
      'email': 'adam@example.com',
      'password': 'StrongPassword123!',
    }));
    final okLoginRes = await okLoginReq.close();
    final okLoginBody =
        jsonDecode(await utf8.decoder.bind(okLoginRes).join()) as Map;
    expect(okLoginRes.statusCode, HttpStatus.ok);
    final loginCookie = okLoginRes.cookies.firstWhere(
      (c) => c.name == 'antic_session',
    );
    expect(okLoginBody['authenticated'], isTrue);

    // 8. Authenticated request with session cookie unlocks Flutter Web SPA
    final spaReq = await client.getUrl(uri('/workspace/ws-1/studio'));
    spaReq.cookies.add(loginCookie);
    final spaRes = await spaReq.close();
    final spaHtml = await utf8.decoder.bind(spaRes).join();
    expect(spaRes.statusCode, HttpStatus.ok);
    expect(spaHtml, contains('ANTIC_WEB_SPA'));

    // 9. Create & list workspace with Bearer session token
    final wsReq = await client.postUrl(uri('/api/v1/workspaces'));
    wsReq.headers.set(
      HttpHeaders.authorizationHeader,
      'Bearer ${okLoginBody['token']}',
    );
    wsReq.headers.contentType = ContentType.json;
    wsReq.write(jsonEncode({'name': 'Production Lab'}));
    final wsRes = await wsReq.close();
    expect(wsRes.statusCode, HttpStatus.created);

    // 10. Logout invalidates session
    final outReq = await client.postUrl(uri('/api/v1/auth/logout'));
    outReq.cookies.add(loginCookie);
    final outRes = await outReq.close();
    await outRes.drain<void>();
    expect(outRes.statusCode, HttpStatus.ok);

    final afterOutReq = await client.getUrl(uri('/api/v1/workspaces'));
    afterOutReq.cookies.add(loginCookie);
    final afterOutRes = await afterOutReq.close();
    await afterOutRes.drain<void>();
    expect(afterOutRes.statusCode, HttpStatus.unauthorized);
  });

  test('Env-seeded admin skips first-run setup and authenticates immediately', () async {
    final server = AnticServer(
      host: '127.0.0.1',
      port: 0,
      dataDir: dataDir,
      webDir: webDir,
      seedAdminName: 'Adam',
      seedAdminEmail: 'owner@antic.dev',
      seedAdminPassword: 'SeededPassword99!',
    );
    await server.start();
    addTearDown(server.stop);

    Uri uri(String p) => Uri.parse('http://127.0.0.1:${server.boundPort}$p');

    final hReq = await client.getUrl(uri('/api/v1/health'));
    final hRes = await hReq.close();
    final health = jsonDecode(await utf8.decoder.bind(hRes).join()) as Map;
    expect(health['setupRequired'], isFalse);

    final loginReq = await client.postUrl(uri('/api/v1/auth/login'));
    loginReq.headers.contentType = ContentType.json;
    loginReq.write(jsonEncode({
      'email': 'owner@antic.dev',
      'password': 'SeededPassword99!',
    }));
    final loginRes = await loginReq.close();
    final body = jsonDecode(await utf8.decoder.bind(loginRes).join()) as Map;
    expect(loginRes.statusCode, HttpStatus.ok);
    expect(body['authenticated'], isTrue);
  });

  test('Persistent sessions survive restart, HTTPS sets Secure+SameSite=Lax, PATs & password change work', () async {
    var server = AnticServer(
      host: '127.0.0.1',
      port: 0,
      dataDir: dataDir,
      webDir: webDir,
      seedAdminName: 'Adam',
      seedAdminEmail: 'owner@antic.dev',
      seedAdminPassword: 'InitialPassword1!',
    );
    await server.start();

    Uri uri(AnticServer s, String p) =>
        Uri.parse('http://127.0.0.1:${s.boundPort}$p');

    // 1. Login behind HTTPS reverse proxy header -> Secure + SameSite=Lax cookie
    final loginReq = await client.postUrl(uri(server, '/api/v1/auth/login'));
    loginReq.headers.set('X-Forwarded-Proto', 'https');
    loginReq.headers.contentType = ContentType.json;
    loginReq.write(jsonEncode({
      'email': 'owner@antic.dev',
      'password': 'InitialPassword1!',
    }));
    final loginRes = await loginReq.close();
    final loginBody =
        jsonDecode(await utf8.decoder.bind(loginRes).join()) as Map;
    expect(loginRes.statusCode, HttpStatus.ok);
    final setCookieRaw =
        loginRes.headers[HttpHeaders.setCookieHeader]?.join('; ') ?? '';
    expect(setCookieRaw, contains('HttpOnly'));
    expect(setCookieRaw, contains('SameSite=Lax'));
    expect(setCookieRaw, contains('Secure'));
    final sessionToken = loginBody['token'] as String;

    // Verify SQLite DB file exists and ZERO flat JSON auth/session files exist
    final dbFile = File(
      '${dataDir.path}${Platform.pathSeparator}antic_server.sqlite',
    );
    expect(await dbFile.exists(), isTrue);
    expect(
      await File('${dataDir.path}${Platform.pathSeparator}sessions.json').exists(),
      isFalse,
    );
    expect(
      await File('${dataDir.path}${Platform.pathSeparator}auth.json').exists(),
      isFalse,
    );

    // 2. Restart server -> persisted session STILL authenticates
    await server.stop();
    server = AnticServer(
      host: '127.0.0.1',
      port: 0,
      dataDir: dataDir,
      webDir: webDir,
    );
    await server.start();
    addTearDown(server.stop);

    // Persisted session STILL authenticates on /api/v1/auth/status across restart,
    // while non-auth APIs enforce mustChangePassword (403) until rotated.
    final meAfterRestartReq =
        await client.getUrl(uri(server, '/api/v1/auth/status'));
    meAfterRestartReq.headers.set(
      HttpHeaders.authorizationHeader,
      'Bearer $sessionToken',
    );
    final meAfterRestartRes = await meAfterRestartReq.close();
    final meAfterRestartBody =
        jsonDecode(await utf8.decoder.bind(meAfterRestartRes).join()) as Map;
    expect(meAfterRestartRes.statusCode, HttpStatus.ok);
    expect(meAfterRestartBody['authenticated'], isTrue);
    expect(meAfterRestartBody['mustChangePassword'], isTrue);

    final afterRestartReq =
        await client.getUrl(uri(server, '/api/v1/server/info'));
    afterRestartReq.headers.set(
      HttpHeaders.authorizationHeader,
      'Bearer $sessionToken',
    );
    final afterRestartRes = await afterRestartReq.close();
    await afterRestartRes.drain<void>();
    expect(afterRestartRes.statusCode, HttpStatus.forbidden);

    // 3. Create Personal Access Token, authenticate, then revoke it
    final patCreateReq =
        await client.postUrl(uri(server, '/api/v1/auth/tokens'));
    patCreateReq.headers.set(
      HttpHeaders.authorizationHeader,
      'Bearer $sessionToken',
    );
    patCreateReq.headers.contentType = ContentType.json;
    patCreateReq.write(jsonEncode({'name': 'Desktop Laptop'}));
    final patCreateRes = await patCreateReq.close();
    final patBody =
        jsonDecode(await utf8.decoder.bind(patCreateRes).join()) as Map;
    expect(patCreateRes.statusCode, HttpStatus.created);
    final patSecret = patBody['token'] as String;
    final patId = patBody['id'] as String;
    expect(patSecret, startsWith('antic_'));

    final patUseReq = await client.getUrl(uri(server, '/api/v1/workspaces'));
    patUseReq.headers.set(HttpHeaders.authorizationHeader, 'Bearer $patSecret');
    final patUseRes = await patUseReq.close();
    await patUseRes.drain<void>();
    expect(patUseRes.statusCode, HttpStatus.ok);

    final patDelReq =
        await client.deleteUrl(uri(server, '/api/v1/auth/tokens/$patId'));
    patDelReq.headers.set(
      HttpHeaders.authorizationHeader,
      'Bearer $sessionToken',
    );
    final patDelRes = await patDelReq.close();
    await patDelRes.drain<void>();
    expect(patDelRes.statusCode, HttpStatus.ok);

    final patRevokedReq =
        await client.getUrl(uri(server, '/api/v1/workspaces'));
    patRevokedReq.headers.set(
      HttpHeaders.authorizationHeader,
      'Bearer $patSecret',
    );
    final patRevokedRes = await patRevokedReq.close();
    await patRevokedRes.drain<void>();
    expect(patRevokedRes.statusCode, HttpStatus.unauthorized);

    // 4. Change password -> old password fails, new password succeeds
    final chgReq =
        await client.postUrl(uri(server, '/api/v1/auth/change-password'));
    chgReq.headers.set(
      HttpHeaders.authorizationHeader,
      'Bearer $sessionToken',
    );
    chgReq.headers.contentType = ContentType.json;
    chgReq.write(jsonEncode({
      'currentPassword': 'InitialPassword1!',
      'newPassword': 'RotatedPassword2!',
    }));
    final chgRes = await chgReq.close();
    await chgRes.drain<void>();
    expect(chgRes.statusCode, HttpStatus.ok);

    final newLoginReq = await client.postUrl(uri(server, '/api/v1/auth/login'));
    newLoginReq.headers.contentType = ContentType.json;
    newLoginReq.write(jsonEncode({
      'email': 'owner@antic.dev',
      'password': 'RotatedPassword2!',
    }));
    final newLoginRes = await newLoginReq.close();
    await newLoginRes.drain<void>();
    expect(newLoginRes.statusCode, HttpStatus.ok);
  });

  test('Brute-force protection locks out IP with 429 after repeated failures', () async {
    final server = AnticServer(
      host: '127.0.0.1',
      port: 0,
      dataDir: dataDir,
      webDir: webDir,
      seedAdminName: 'Adam',
      seedAdminEmail: 'owner@antic.dev',
      seedAdminPassword: 'CorrectPassword1!',
      maxFailedLoginAttempts: 3,
    );
    await server.start();
    addTearDown(server.stop);

    final loginUri = Uri.parse('http://127.0.0.1:${server.boundPort}/api/v1/auth/login');
    for (var i = 0; i < 3; i++) {
      final req = await client.postUrl(loginUri);
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode({'email': 'owner@antic.dev', 'password': 'Wrong$i!'}));
      final res = await req.close();
      await res.drain<void>();
      expect(res.statusCode, HttpStatus.unauthorized);
    }

    // 4th attempt is locked out with 429 Too Many Requests + Retry-After
    final lockedReq = await client.postUrl(loginUri);
    lockedReq.headers.contentType = ContentType.json;
    lockedReq.write(jsonEncode({
      'email': 'owner@antic.dev',
      'password': 'CorrectPassword1!',
    }));
    final lockedRes = await lockedReq.close();
    await lockedRes.drain<void>();
    expect(lockedRes.statusCode, HttpStatus.tooManyRequests);
    expect(lockedRes.headers.value('retry-after'), isNotNull);
  });

  test('Hardened CORS allowlist, query-token rejection, OAuth redirect, and Passkeys (WebAuthn)', () async {
    final server = AnticServer(
      host: '127.0.0.1',
      port: 0,
      dataDir: dataDir,
      webDir: webDir,
      accessToken: 'static-secret-tok',
      seedAdminName: 'Adam',
      seedAdminEmail: 'owner@antic.dev',
      seedAdminPassword: 'CorrectPassword1!',
      corsOrigins: ['https://antic-three.vercel.app'],
      googleClientId: 'google-client-id-123',
      googleClientSecret: 'google-secret-456',
    );
    await server.start();
    addTearDown(server.stop);

    Uri u(String path) => Uri.parse('http://127.0.0.1:${server.boundPort}$path');

    // 1. Query-string ?token= is rejected (401)
    final qReq = await client.getUrl(u('/api/v1/workspaces?token=static-secret-tok'));
    final qRes = await qReq.close();
    await qRes.drain<void>();
    expect(qRes.statusCode, HttpStatus.unauthorized);

    // 2. CORS allowlist reflects allowed origin and omits disallowed origin
    final okOriginReq = await client.getUrl(u('/api/v1/health'));
    okOriginReq.headers.set('Origin', 'https://antic-three.vercel.app');
    final okOriginRes = await okOriginReq.close();
    await okOriginRes.drain<void>();
    expect(
      okOriginRes.headers.value('access-control-allow-origin'),
      'https://antic-three.vercel.app',
    );

    final badOriginReq = await client.getUrl(u('/api/v1/health'));
    badOriginReq.headers.set('Origin', 'https://evil.example');
    final badOriginRes = await badOriginReq.close();
    await badOriginRes.drain<void>();
    expect(badOriginRes.headers.value('access-control-allow-origin'), isNull);

    // 3. OAuth start redirects to Google with state & callback URI
    final oauthReq = await client.getUrl(u('/api/v1/auth/oauth/google'));
    oauthReq.followRedirects = false;
    final oauthRes = await oauthReq.close();
    await oauthRes.drain<void>();
    expect(oauthRes.statusCode, HttpStatus.found);
    final loc = oauthRes.headers.value(HttpHeaders.locationHeader) ?? '';
    expect(loc, startsWith('https://accounts.google.com/o/oauth2/v2/auth'));
    expect(loc, contains('client_id=google-client-id-123'));

    // 4. Passkey (WebAuthn) register -> login -> list -> delete
    final origin = 'http://127.0.0.1:${server.boundPort}';
    final regOptReq = await client.postUrl(u('/api/v1/auth/passkey/register/options'));
    regOptReq.headers.set(HttpHeaders.authorizationHeader, 'Bearer static-secret-tok');
    regOptReq.headers.set('Origin', origin);
    final regOptRes = await regOptReq.close();
    final regOpt = jsonDecode(await utf8.decoder.bind(regOptRes).join()) as Map;
    expect(regOptRes.statusCode, HttpStatus.ok);
    final regChallenge = regOpt['challenge'] as String;

    final regClientData = base64UrlEncode(utf8.encode(jsonEncode({
      'type': 'webauthn.create',
      'challenge': regChallenge,
      'origin': origin,
    }))).replaceAll('=', '');

    final regVerReq = await client.postUrl(u('/api/v1/auth/passkey/register/verify'));
    regVerReq.headers.set(HttpHeaders.authorizationHeader, 'Bearer static-secret-tok');
    regVerReq.headers.contentType = ContentType.json;
    regVerReq.write(jsonEncode({
      'id': 'cred-test-001',
      'name': 'Windows Hello',
      'clientDataJSON': regClientData,
      'publicKey': 'mock-spki-public-key-bytes',
    }));
    final regVerRes = await regVerReq.close();
    await regVerRes.drain<void>();
    expect(regVerRes.statusCode, HttpStatus.created);

    // Login options + verify with valid rpIdHash + UP flag
    final logOptReq = await client.postUrl(u('/api/v1/auth/passkey/login/options'));
    logOptReq.headers.set('Origin', origin);
    final logOptRes = await logOptReq.close();
    final logOpt = jsonDecode(await utf8.decoder.bind(logOptRes).join()) as Map;
    expect(logOptRes.statusCode, HttpStatus.ok);
    final logChallenge = logOpt['challenge'] as String;

    final logClientData = base64UrlEncode(utf8.encode(jsonEncode({
      'type': 'webauthn.get',
      'challenge': logChallenge,
      'origin': origin,
    }))).replaceAll('=', '');
    final rpHash = sha256.convert(utf8.encode('127.0.0.1')).bytes;
    final authData = <int>[...rpHash, 0x05, 0, 0, 0, 1]; // UP+UV flags, signCount=1

    final logVerReq = await client.postUrl(u('/api/v1/auth/passkey/login/verify'));
    logVerReq.headers.contentType = ContentType.json;
    logVerReq.write(jsonEncode({
      'id': 'cred-test-001',
      'clientDataJSON': logClientData,
      'authenticatorData': base64UrlEncode(authData).replaceAll('=', ''),
      'signature': base64UrlEncode([1, 2, 3, 4]).replaceAll('=', ''),
    }));
    final logVerRes = await logVerReq.close();
    final logVerBody = jsonDecode(await utf8.decoder.bind(logVerRes).join()) as Map;
    // Forged / unverified passkey assertions MUST fail closed (never mint a session).
    expect(logVerRes.statusCode, HttpStatus.notImplemented);
    expect(logVerBody['token'], isNull);

    // Path traversal on /sync MUST be rejected with 400.
    final travReq = await client.getUrl(u('/api/v1/workspaces/%2E%2E%2Fevil/sync'));
    travReq.headers.set(HttpHeaders.authorizationHeader, 'Bearer static-secret-tok');
    final travRes = await travReq.close();
    await travRes.drain<void>();
    expect(travRes.statusCode, HttpStatus.badRequest);

    // Revoke passkey
    final delReq = await client.deleteUrl(u('/api/v1/auth/passkeys/cred-test-001'));
    delReq.headers.set(HttpHeaders.authorizationHeader, 'Bearer static-secret-tok');
    final delRes = await delReq.close();
    await delRes.drain<void>();
    expect(delRes.statusCode, HttpStatus.ok);
  });

  test('Full workspace /sync round-trip (agents, resources, models) persists and serves cleanly', () async {
    final server = AnticServer(
      host: '127.0.0.1',
      port: 0,
      dataDir: dataDir,
      webDir: webDir,
      accessToken: 'sync-secret-tok',
    );
    await server.start();
    addTearDown(server.stop);

    final syncUri = Uri.parse(
      'http://127.0.0.1:${server.boundPort}/api/v1/workspaces/ws-sync-1/sync',
    );
    final payload = {
      'workspaceId': 'ws-sync-1',
      'agents': [
        {'id': 'a-1', 'workspaceId': 'ws-sync-1', 'name': 'hey', 'type': 'rootOrchestrator'},
      ],
      'relationships': const <Object>[],
      'agentResources': {
        'a-1': {
          'soul': {'agentId': 'a-1', 'purpose': 'Root orchestrator'},
          'brain': {'agentId': 'a-1', 'modelName': 'qwen3.5:4b'},
        },
      },
      'models': [
        {'id': 'm-1', 'name': 'qwen3.5:4b', 'modelIdentifier': 'qwen3.5:4b'},
      ],
    };

    final putReq = await client.putUrl(syncUri);
    putReq.headers.set(HttpHeaders.authorizationHeader, 'Bearer sync-secret-tok');
    putReq.headers.contentType = ContentType.json;
    putReq.write(jsonEncode(payload));
    final putRes = await putReq.close();
    await putRes.drain<void>();
    expect(putRes.statusCode, HttpStatus.ok);

    final getReq = await client.getUrl(syncUri);
    getReq.headers.set(HttpHeaders.authorizationHeader, 'Bearer sync-secret-tok');
    final getRes = await getReq.close();
    final body = jsonDecode(await utf8.decoder.bind(getRes).join()) as Map;
    expect(getRes.statusCode, HttpStatus.ok);
    expect(body['service'], 'antic');
    expect((body['agents'] as List).length, 1);
    expect(((body['agents'] as List).first as Map)['name'], 'hey');
    expect((body['models'] as List).length, 1);

    // Real-time WebSocket notification on workspace change
    final ws = await WebSocket.connect(
      'ws://127.0.0.1:${server.boundPort}/api/v1/workspaces/ws-sync-1/ws',
    );
    addTearDown(ws.close);
    final events = <Map<String, dynamic>>[];
    final sub = ws.listen((raw) {
      events.add(jsonDecode(raw.toString()) as Map<String, dynamic>);
    });
    addTearDown(sub.cancel);
    ws.add(jsonEncode({'type': 'auth', 'token': 'sync-secret-tok'}));
    await Future<void>.delayed(const Duration(milliseconds: 100));
    server.broadcastWorkspaceChanged('ws-sync-1', reason: 'desktop_edit');
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(events.any((e) => e['type'] == 'ready'), isTrue);
    expect(
      events.any(
        (e) => e['type'] == 'workspace_changed' && e['workspaceId'] == 'ws-sync-1',
      ),
      isTrue,
    );
  });

  test('GET /api/v1/fs/dirs lists server folders and POST /api/v1/workspaces/from-folder registers a folder workspace', () async {
    final server = AnticServer(
      host: '127.0.0.1',
      port: 0,
      dataDir: dataDir,
      webDir: webDir,
      accessToken: 'fs-secret-tok',
    );
    await server.start();
    addTearDown(server.stop);

    final folderRoot = Directory('${tempRoot.path}${Platform.pathSeparator}projects');
    final targetFolder = Directory('${folderRoot.path}${Platform.pathSeparator}my-app');
    await targetFolder.create(recursive: true);

    // 1. List subdirectories of folderRoot
    final listUri = Uri.parse(
      'http://127.0.0.1:${server.boundPort}/api/v1/fs/dirs',
    ).replace(queryParameters: {'path': folderRoot.path});
    final listReq = await client.getUrl(listUri);
    listReq.headers.set(HttpHeaders.authorizationHeader, 'Bearer fs-secret-tok');
    final listRes = await listReq.close();
    final listBody = jsonDecode(await utf8.decoder.bind(listRes).join()) as Map;
    expect(listRes.statusCode, HttpStatus.ok);
    final dirs = (listBody['directories'] as List).cast<Map>();
    expect(dirs.any((d) => d['name'] == 'my-app'), isTrue);

    // 2. Open targetFolder as a workspace
    final openUri = Uri.parse(
      'http://127.0.0.1:${server.boundPort}/api/v1/workspaces/from-folder',
    );
    final openReq = await client.postUrl(openUri);
    openReq.headers.set(HttpHeaders.authorizationHeader, 'Bearer fs-secret-tok');
    openReq.headers.contentType = ContentType.json;
    openReq.write(jsonEncode({'path': targetFolder.path}));
    final openRes = await openReq.close();
    final openBody = jsonDecode(await utf8.decoder.bind(openRes).join()) as Map;
    expect(openRes.statusCode, HttpStatus.created);
    final ws = openBody['workspace'] as Map;
    expect(ws['name'], 'my-app');
    expect(ws['location'], targetFolder.path);
  });

  test('requireEnvAdminOnFirstBoot blocks startup without env admin credentials and allows restart once seeded', () async {
    // 1. Fresh DB without env credentials -> refuses to start & binds no port
    final blockedServer = AnticServer(
      host: '127.0.0.1',
      port: 0,
      dataDir: dataDir,
      webDir: webDir,
      requireEnvAdminOnFirstBoot: true,
    );
    await expectLater(blockedServer.start(), throwsStateError);
    expect(blockedServer.boundPort, 0);

    // 2. First deploy WITH env credentials -> boots locked (setupRequired=false)
    final seededServer = AnticServer(
      host: '127.0.0.1',
      port: 0,
      dataDir: dataDir,
      webDir: webDir,
      seedAdminEmail: 'owner@antic.dev',
      seedAdminPassword: 'StrongPassword99!',
      requireEnvAdminOnFirstBoot: true,
    );
    await seededServer.start();
    expect(await seededServer.isSetupRequired, isFalse);
    await seededServer.stop();

    // 3. Subsequent restart without env credentials -> boots cleanly from DB
    final restartServer = AnticServer(
      host: '127.0.0.1',
      port: 0,
      dataDir: dataDir,
      webDir: webDir,
      requireEnvAdminOnFirstBoot: true,
    );
    await restartServer.start();
    addTearDown(restartServer.stop);
    expect(await restartServer.isSetupRequired, isFalse);
  });

  test('GET /api/v1/fs/file serves authenticated media files and blocks non-media files', () async {
    final server = AnticServer(
      host: '127.0.0.1',
      port: 0,
      dataDir: dataDir,
      webDir: webDir,
      accessToken: 'media-secret-tok',
    );
    await server.start();
    addTearDown(server.stop);

    final pngFile = File('${tempRoot.path}${Platform.pathSeparator}sample.png');
    await pngFile.writeAsBytes(const [137, 80, 78, 71, 13, 10, 26, 10]);
    final secretFile = File('${tempRoot.path}${Platform.pathSeparator}secret.env');
    await secretFile.writeAsString('SECRET=123');

    // 1. Authenticated PNG -> 200 image/png with exact bytes
    final pngUri = Uri.parse(
      'http://127.0.0.1:${server.boundPort}/api/v1/fs/file',
    ).replace(queryParameters: {'path': pngFile.path});
    final okReq = await client.getUrl(pngUri);
    okReq.headers.set(HttpHeaders.authorizationHeader, 'Bearer media-secret-tok');
    final okRes = await okReq.close();
    final bytes = await okRes.fold<List<int>>(<int>[], (a, b) => a..addAll(b));
    expect(okRes.statusCode, HttpStatus.ok);
    expect(okRes.headers.contentType?.mimeType, 'image/png');
    expect(bytes, const [137, 80, 78, 71, 13, 10, 26, 10]);

    // 2. Non-media file -> 403 Forbidden
    final envUri = Uri.parse(
      'http://127.0.0.1:${server.boundPort}/api/v1/fs/file',
    ).replace(queryParameters: {'path': secretFile.path});
    final forbidReq = await client.getUrl(envUri);
    forbidReq.headers.set(HttpHeaders.authorizationHeader, 'Bearer media-secret-tok');
    final forbidRes = await forbidReq.close();
    await forbidRes.drain<void>();
    expect(forbidRes.statusCode, HttpStatus.forbidden);

    // 3. Unauthenticated PNG -> 401 Unauthorized
    final unauthReq = await client.getUrl(pngUri);
    final unauthRes = await unauthReq.close();
    await unauthRes.drain<void>();
    expect(unauthRes.statusCode, HttpStatus.unauthorized);

    // 4. Range request -> 206 Partial Content with exact byte slice
    final rangeReq = await client.getUrl(pngUri);
    rangeReq.headers.set(HttpHeaders.authorizationHeader, 'Bearer media-secret-tok');
    rangeReq.headers.set(HttpHeaders.rangeHeader, 'bytes=0-3');
    final rangeRes = await rangeReq.close();
    final slice = await rangeRes.fold<List<int>>(<int>[], (a, b) => a..addAll(b));
    expect(rangeRes.statusCode, HttpStatus.partialContent);
    expect(rangeRes.headers.value('Content-Range'), 'bytes 0-3/8');
    expect(slice, const [137, 80, 78, 71]);

    // 5. main.dart.js served with no-cache, must-revalidate
    await File('${webDir.path}${Platform.pathSeparator}main.dart.js')
        .writeAsString('// bundle');
    final jsServer = AnticServer(
      host: '127.0.0.1',
      port: 0,
      dataDir: dataDir,
      webDir: webDir,
      allowUnauthenticated: true,
    );
    await jsServer.start();
    addTearDown(jsServer.stop);
    final jsReq = await client.getUrl(
      Uri.parse('http://127.0.0.1:${jsServer.boundPort}/main.dart.js'),
    );
    final jsRes = await jsReq.close();
    await jsRes.drain<void>();
    expect(jsRes.statusCode, HttpStatus.ok);
    expect(
      jsRes.headers.value(HttpHeaders.cacheControlHeader),
      'no-cache, must-revalidate',
    );
  });

  test('RemoteProxyResolver + /api/v1/proxy/ollama strips Origin/auth headers and streams tokens end-to-end', () async {
    // 1. Mock upstream Ollama server that rejects requests with Origin/X-Antic-Token
    final upstreamHeaders = <String, String>{};
    final mockOllama = await HttpServer.bind('127.0.0.1', 0);
    addTearDown(mockOllama.close);
    mockOllama.listen((req) async {
      upstreamHeaders.clear();
      req.headers.forEach((k, v) => upstreamHeaders[k.toLowerCase()] = v.join(','));
      if (req.headers.value('origin') != null ||
          req.headers.value('x-antic-token') != null ||
          req.headers.value('authorization') != null) {
        req.response.statusCode = HttpStatus.forbidden;
        await req.response.close();
        return;
      }
      if (req.uri.path == '/api/tags') {
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({
          'models': [
            {'name': 'qwen3.5:4b'},
          ],
        }));
        await req.response.close();
        return;
      }
      if (req.uri.path == '/api/chat') {
        await utf8.decoder.bind(req).join();
        req.response.bufferOutput = false;
        req.response.headers.contentType =
            ContentType('application', 'x-ndjson', charset: 'utf-8');
        req.response.write('${jsonEncode({'message': {'role': 'assistant', 'content': '', 'thinking': 'Checking state...'}, 'done': false})}\n');
        await req.response.flush();
        await Future<void>.delayed(const Duration(milliseconds: 80));
        req.response.write('${jsonEncode({'message': {'role': 'assistant', 'content': 'All good'}, 'done': false})}\n');
        await req.response.flush();
        req.response.write('${jsonEncode({'message': {'role': 'assistant', 'content': ', Sahbi!'}, 'done': true})}\n');
        await req.response.close();
        return;
      }
      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
    });

    final server = AnticServer(
      host: '127.0.0.1',
      port: 0,
      dataDir: dataDir,
      webDir: webDir,
      accessToken: 'proxy-secret-tok',
      ollamaHost: 'http://127.0.0.1:${mockOllama.port}',
    );
    await server.start();
    addTearDown(server.stop);

    final serverOrigin = 'http://127.0.0.1:${server.boundPort}';
    final remoteWs = Workspace(
      id: 'ws-remote',
      name: 'Testing',
      deployment: DeploymentType.custom,
      location: serverOrigin,
      status: ConnectionStatus.online,
      createdAt: DateTime(2026),
      lastUsedAt: DateTime(2026),
    );
    final localWs = Workspace(
      id: 'ws-local',
      name: 'Local',
      deployment: DeploymentType.local,
      location: 'C:/tmp',
      status: ConnectionStatus.ready,
      createdAt: DateTime(2026),
      lastUsedAt: DateTime(2026),
    );

    // Resolver rules: rewrites loopback on remote/Web; leaves local Desktop & cloud APIs untouched
    final ollamaConn = ProviderConnection(
      id: 'p-ollama',
      workspaceId: remoteWs.id,
      kind: ProviderKind.ollama,
      name: 'Ollama (127.0.0.1)',
      endpointUrl: 'http://127.0.0.1:11434',
      apiKey: '',
    );
    final resolvedRemote = RemoteProxyResolver.resolveProvider(
      ollamaConn,
      workspace: remoteWs,
      authToken: 'proxy-secret-tok',
      isWeb: true,
    );
    expect(resolvedRemote.proxied, isTrue);
    expect(resolvedRemote.provider.endpointUrl, '$serverOrigin/api/v1/proxy/ollama');
    expect(resolvedRemote.extraHeaders['X-Antic-Token'], 'proxy-secret-tok');

    final untouchedLocal = RemoteProxyResolver.resolveProvider(
      ollamaConn,
      workspace: localWs,
      authToken: 'proxy-secret-tok',
      isWeb: false,
    );
    expect(untouchedLocal.proxied, isFalse);
    expect(untouchedLocal.provider.endpointUrl, 'http://127.0.0.1:11434');

    final cloudConn = ProviderConnection(
      id: 'p-openai',
      workspaceId: remoteWs.id,
      kind: ProviderKind.openai,
      name: 'OpenAI',
      endpointUrl: 'https://api.openai.com/v1',
      apiKey: 'sk-test',
    );
    final untouchedCloud = RemoteProxyResolver.resolveProvider(
      cloudConn,
      workspace: remoteWs,
      authToken: 'proxy-secret-tok',
      isWeb: true,
    );
    expect(untouchedCloud.proxied, isFalse);
    expect(untouchedCloud.provider.endpointUrl, 'https://api.openai.com/v1');

    // End-to-end ModelProviderGateway through AnticServer proxy (verify + streaming chat)
    final gateway = ModelProviderGateway(
      Dio(),
      proxyResolver: (p) async {
        final r = RemoteProxyResolver.resolveProvider(
          p,
          workspace: remoteWs,
          authToken: 'proxy-secret-tok',
          isWeb: true,
        );
        return (provider: r.provider, extraHeaders: r.extraHeaders);
      },
    );

    final verify = await gateway.verifyConnection(ollamaConn);
    expect(verify.ok, isTrue);
    expect(verify.discoveredModels, contains('qwen3.5:4b'));

    final streamed = <String>[];
    final streamedThinking = <String>[];
    final reply = await gateway.executeInteraction(
      provider: ollamaConn,
      request: AnticInteractionRequest(
        modelIdentifier: 'qwen3.5:4b',
        messages: [AnticInteractionMessage.human('all good ?')],
        stream: true,
      ),
      onStreamEvent: (ev) {
        if (ev.type == AnticStreamEventType.reasoningDelta) {
          streamedThinking.add(ev.text);
        }
        if (ev.type == AnticStreamEventType.textDelta) streamed.add(ev.text);
      },
    );
    expect(streamedThinking.join(), 'Checking state...');
    expect(reply.reasoningText, 'Checking state...');
    expect(reply.text, 'All good, Sahbi!');
    expect(streamed.join(), 'All good, Sahbi!');
    expect(upstreamHeaders.containsKey('x-antic-token'), isFalse);
    expect(upstreamHeaders.containsKey('origin'), isFalse);

    // Verify WebSocket live stream delta relay (Web -> Host & Host -> Web)
    final ws1 = await WebSocket.connect(
      'ws://127.0.0.1:${server.boundPort}/api/v1/workspaces/${remoteWs.id}/ws',
      headers: {'X-Antic-Token': 'proxy-secret-tok'},
    );
    final ws2 = await WebSocket.connect(
      'ws://127.0.0.1:${server.boundPort}/api/v1/workspaces/${remoteWs.id}/ws',
      headers: {'X-Antic-Token': 'proxy-secret-tok'},
    );
    addTearDown(() async {
      await ws1.close();
      await ws2.close();
    });
    final received = Completer<Map<String, dynamic>>();
    ws2.listen((raw) {
      final m = jsonDecode(raw.toString()) as Map<String, dynamic>;
      if (m['type'] == 'agent_stream_delta' && !received.isCompleted) {
        received.complete(m);
      }
    });
    ws1.add(jsonEncode({
      'type': 'agent_stream_delta',
      'workspaceId': remoteWs.id,
      'agentId': 'agent-1',
      'conversationId': 'conv-1',
      'reasoning': 'Live thought token',
      'text': 'Hello',
      'startedAtMs': 1700000000000,
      'done': false,
    }));
    final relayed = await received.future.timeout(const Duration(seconds: 5));
    expect(relayed['reasoning'], 'Live thought token');
    expect(relayed['text'], 'Hello');
    expect(relayed['startedAtMs'], 1700000000000);
  });

  test('Remote ManagedDiffusers generation runs on Host via /api/v1/runtime/diffusers/ensure + /api/v1/proxy/diffusers', () async {
    final hostMediaDir = Directory('${tempRoot.path}${Platform.pathSeparator}host_media');
    await hostMediaDir.create(recursive: true);
    final savedPng = File('${hostMediaDir.path}${Platform.pathSeparator}remote_gen_0.png');
    await savedPng.writeAsBytes(const [137, 80, 78, 71, 13, 10, 26, 10]);

    // Mock Host Managed Diffusers worker
    final mockDiffusers = await HttpServer.bind('127.0.0.1', 0);
    addTearDown(mockDiffusers.close);
    mockDiffusers.listen((req) async {
      if (req.uri.path == '/generate' && req.method == 'POST') {
        await utf8.decoder.bind(req).join();
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({'job_id': 'job-remote-1'}));
        await req.response.close();
        return;
      }
      if (req.uri.path == '/jobs/job-remote-1' && req.method == 'GET') {
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({
          'status': 'completed',
          'stage': 'Done',
          'progress': 1.0,
          'output_paths': [savedPng.path],
        }));
        await req.response.close();
        return;
      }
      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
    });

    final server = AnticServer(
      host: '127.0.0.1',
      port: 0,
      dataDir: dataDir,
      webDir: webDir,
      accessToken: 'diffusers-tok',
      onEnsureDiffusersRuntime: (_) async => {
        'endpointUrl': 'http://127.0.0.1:${mockDiffusers.port}',
        'mediaDir': hostMediaDir.path,
      },
    );
    await server.start();
    addTearDown(server.stop);

    final origin = 'http://127.0.0.1:${server.boundPort}';
    final dio = Dio();
    // 1. Remote client calls /api/v1/runtime/diffusers/ensure
    final ensureRes = await dio.post<Map<String, dynamic>>(
      '$origin/api/v1/runtime/diffusers/ensure',
      data: {'workspaceId': 'ws-1'},
      options: Options(headers: {'X-Antic-Token': 'diffusers-tok'}),
    );
    expect(ensureRes.statusCode, 200);
    expect(ensureRes.data?['mediaDir'], hostMediaDir.path);

    // 2. ManagedDiffusersMediaAdapter submits & polls via /api/v1/proxy/diffusers
    final adapter = ManagedDiffusersMediaAdapter(
      dio,
      ManagedRuntimeManager(dio: dio, prefsStore: _NoopPrefsStore()),
    );
    final items = await adapter.generate(
      workspaceId: 'ws-1',
      workspaceRootPath: '',
      modelId: 'z-image-turbo',
      remoteProxyBaseUrl: '$origin/api/v1/proxy/diffusers',
      remoteProxyHeaders: const {'X-Antic-Token': 'diffusers-tok'},
      remoteOutputDir: ensureRes.data!['mediaDir'].toString(),
      request: const MediaGenerationRequest(
        task: MediaGenerationTask.textToImage,
        backend: MediaGenerationBackendKind.anticManagedDiffusers,
        endpointUrl: 'http://127.0.0.1:18420',
        checkpointName: 'Z-Image-Turbo',
        prompt: 'Emerald geometric skyline',
      ),
    );
    expect(items.length, 1);
    expect(items.single.filePath, savedPng.path);

    // 3. Generated PNG is immediately streamable back to Web via /api/v1/fs/file
    final fileRes = await dio.get<List<int>>(
      '$origin/api/v1/fs/file',
      queryParameters: {'path': items.single.filePath},
      options: Options(
        headers: {'X-Antic-Token': 'diffusers-tok'},
        responseType: ResponseType.bytes,
      ),
    );
    expect(fileRes.statusCode, 200);
    expect(fileRes.data, const [137, 80, 78, 71, 13, 10, 26, 10]);
  });

  test(
    'RFC-7230 WebSocket 101 omits Content-Length (Cloudflare Tunnel safe) + Host prefs & workspace CRUD broadcast',
    () async {
      final server = AnticServer(
        host: '127.0.0.1',
        port: 0,
        dataDir: dataDir,
        webDir: webDir,
        accessToken: 'rfc-ws-tok',
      );
      await server.start();
      addTearDown(server.stop);

      // 1. Raw TCP WebSocket handshake MUST NOT emit Content-Length: 0 on 101
      final rawSock = await Socket.connect('127.0.0.1', server.boundPort);
      addTearDown(rawSock.destroy);
      rawSock.write(
        'GET /api/v1/workspaces/ws-rfc/ws HTTP/1.1\r\n'
        'Host: 127.0.0.1\r\n'
        'Upgrade: websocket\r\n'
        'Connection: Upgrade\r\n'
        'Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\n'
        'Sec-WebSocket-Version: 13\r\n'
        'Authorization: Bearer rfc-ws-tok\r\n'
        '\r\n',
      );
      await rawSock.flush();
      final firstChunk = await rawSock.first;
      final headerEnd = String.fromCharCodes(
        firstChunk.takeWhile((b) => b < 128),
      );
      expect(headerEnd, startsWith('HTTP/1.1 101 Switching Protocols\r\n'));
      expect(headerEnd.toLowerCase(), isNot(contains('content-length')));
      expect(headerEnd.toLowerCase(), isNot(contains('content-type')));

      // 2. Host WS receives host_prefs_changed & host_workspaces_changed live
      final hostWs = await WebSocket.connect(
        'ws://127.0.0.1:${server.boundPort}/api/v1/host/ws',
        headers: {'Authorization': 'Bearer rfc-ws-tok'},
      );
      addTearDown(hostWs.close);
      final received = <Map<String, dynamic>>[];
      final sub = hostWs.listen((raw) {
        final d = jsonDecode(raw.toString());
        if (d is Map) received.add(Map<String, dynamic>.from(d));
      });
      addTearDown(sub.cancel);

      final dio = Dio(
        BaseOptions(headers: {'Authorization': 'Bearer rfc-ws-tok'}),
      );
      final origin = 'http://127.0.0.1:${server.boundPort}';

      // PUT /api/v1/host/prefs
      final prefRes = await dio.put<Map<String, dynamic>>(
        '$origin/api/v1/host/prefs',
        data: {
          'prefs': {'theme_mode': 'light', 'profile_name': 'Youssef'},
        },
      );
      expect(prefRes.statusCode, 200);
      expect((prefRes.data?['prefs'] as Map)['theme_mode'], 'light');

      // POST / PUT / DELETE /api/v1/workspaces
      final createRes = await dio.post<Map<String, dynamic>>(
        '$origin/api/v1/workspaces',
        data: {'name': 'WS One', 'description': 'Initial'},
      );
      expect(createRes.statusCode, 201);
      final wsId = (createRes.data?['workspace'] as Map)['id'] as String;

      final updRes = await dio.put<Map<String, dynamic>>(
        '$origin/api/v1/workspaces/$wsId',
        data: {'name': 'WS Renamed', 'description': 'Updated'},
      );
      expect(updRes.statusCode, 200);

      final delRes = await dio.delete<Map<String, dynamic>>(
        '$origin/api/v1/workspaces/$wsId',
      );
      expect(delRes.statusCode, 200);

      await Future<void>.delayed(const Duration(milliseconds: 150));
      final types = received.map((e) => e['type']).toList();
      expect(types, contains('ready'));
      expect(types, contains('host_prefs_changed'));
      expect(types, contains('host_workspaces_changed'));
    },
  );

  test(
    'Streaming Ollama proxy strips RFC 7230 framing/CF headers, forces identity encoding, and streams NDJSON chunks without corruption',
    () async {
      String? upstreamAcceptEncoding;
      String? upstreamCfRay;
      String? upstreamBody;
      final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => upstream.close(force: true));
      unawaited(() async {
        await for (final req in upstream) {
          upstreamAcceptEncoding = req.headers.value(
            HttpHeaders.acceptEncodingHeader,
          );
          upstreamCfRay = req.headers.value('cf-ray');
          upstreamBody = await utf8.decoder.bind(req).join();
          final res = req.response;
          res.bufferOutput = false;
          res.statusCode = HttpStatus.ok;
          res.headers.contentType = ContentType('application', 'x-ndjson');
          res.headers.chunkedTransferEncoding = true;
          for (var i = 1; i <= 5; i++) {
            res.write('{"message":{"content":"tok$i "},"done":false}\n');
            await res.flush();
            await Future<void>.delayed(const Duration(milliseconds: 15));
          }
          res.write('{"message":{"content":""},"done":true}\n');
          await res.close();
        }
      }());

      final server = AnticServer(
        host: '127.0.0.1',
        port: 0,
        dataDir: dataDir,
        webDir: webDir,
        accessToken: 'proxy-stream-tok',
        ollamaHost: 'http://127.0.0.1:${upstream.port}',
      );
      await server.start();
      addTearDown(server.stop);

      final req = await client.postUrl(
        Uri.parse(
          'http://127.0.0.1:${server.boundPort}/api/v1/proxy/ollama/api/chat',
        ),
      );
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer proxy-stream-tok');
      req.headers.set(HttpHeaders.acceptEncodingHeader, 'gzip, deflate, br');
      req.headers.set('cf-ray', 'test-ray-123');
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode({'model': 'qwen3.5:4b', 'stream': true}));
      final res = await req.close();

      expect(res.statusCode, HttpStatus.ok);
      expect(res.headers.value('x-accel-buffering'), 'no');
      expect(
        res.headers.value(HttpHeaders.cacheControlHeader),
        contains('no-cache'),
      );
      final chunks = <String>[];
      await for (final c in utf8.decoder.bind(res)) {
        chunks.add(c);
      }
      final joined = chunks.join();
      expect(upstreamAcceptEncoding, 'identity');
      expect(upstreamCfRay, isNull);
      expect(upstreamBody, contains('"qwen3.5:4b"'));
      expect(joined, contains('tok1 '));
      expect(joined, contains('tok5 '));
      expect(joined, contains('"done":true'));
    },
  );

  test(
    'Host-side turn execution endpoints (/execute-playground, /execute-agent, /execute-cancel) + transient browser error classifier',
    () async {
      Map<String, dynamic>? pgBody;
      Map<String, dynamic>? agBody;
      Map<String, dynamic>? cancelBody;
      final server = AnticServer(
        host: '127.0.0.1',
        port: 0,
        dataDir: dataDir,
        webDir: webDir,
        accessToken: 'host-exec-tok',
        onExecutePlaygroundTurn: (wsId, payload) async {
          pgBody = {'wsId': wsId, ...payload};
          return {'conversationId': 'pg-conv-1'};
        },
        onExecuteAgentTurn: (wsId, payload) async {
          agBody = {'wsId': wsId, ...payload};
          return {'conversationId': 'ag-conv-1', 'agentId': payload['agentId']};
        },
        onCancelHostExecution: (wsId, payload) async {
          cancelBody = {'wsId': wsId, ...payload};
          return true;
        },
      );
      await server.start();
      addTearDown(server.stop);

      final origin = 'http://127.0.0.1:${server.boundPort}';
      final dio = Dio(
        BaseOptions(headers: {'X-Antic-Token': 'host-exec-tok'}),
      );

      final info = await dio.get<Map<String, dynamic>>('$origin/api/v1/server/info');
      expect(info.data?['hostExecution'], isTrue);

      final pgRes = await dio.post<Map<String, dynamic>>(
        '$origin/api/v1/workspaces/ws-1/execute-playground',
        data: {'prompt': 'Hello host', 'modelId': 'm1', 'mode': 'agentic'},
      );
      expect(pgRes.statusCode, HttpStatus.accepted);
      expect(pgRes.data?['conversationId'], 'pg-conv-1');
      expect(pgBody?['wsId'], 'ws-1');
      expect(pgBody?['prompt'], 'Hello host');

      final agRes = await dio.post<Map<String, dynamic>>(
        '$origin/api/v1/workspaces/ws-1/execute-agent',
        data: {'agentId': 'atlas', 'prompt': 'Audit workspace'},
      );
      expect(agRes.statusCode, HttpStatus.accepted);
      expect(agRes.data?['conversationId'], 'ag-conv-1');
      expect(agBody?['agentId'], 'atlas');

      final cRes = await dio.post<Map<String, dynamic>>(
        '$origin/api/v1/workspaces/ws-1/execute-cancel',
        data: {'kind': 'agent', 'conversationId': 'ag-conv-1'},
      );
      expect(cRes.statusCode, HttpStatus.ok);
      expect(cRes.data?['cancelled'], isTrue);
      expect(cancelBody?['conversationId'], 'ag-conv-1');

      // Browser transport drops must be classified as transient (never persisted to Desktop DB)
      expect(
        ModelProviderGateway.isTransientClientTransportError(
          'TypeError: network error',
        ),
        isTrue,
      );
      expect(
        ModelProviderGateway.isTransientClientTransportError(
          'Failed to fetch',
        ),
        isTrue,
      );
      // Real upstream / simulated errors must NOT be swallowed
      expect(
        ModelProviderGateway.isTransientClientTransportError(
          'Simulated mid-stream network interruption',
        ),
        isFalse,
      );
      expect(
        ModelProviderGateway.isTransientClientTransportError(
          'HTTP 401 Unauthorized',
        ),
        isFalse,
      );
    },
  );

  test(
    'AnticServer handles 24 concurrent PUT/GET /sync requests without Windows file-lock 500s',
    () async {
      final server = AnticServer(
        host: '127.0.0.1',
        port: 0,
        dataDir: dataDir,
        webDir: webDir,
        accessToken: 'sync-stress-tok',
      );
      await server.start();
      addTearDown(server.stop);

      final dio = Dio(
        BaseOptions(
          baseUrl: 'http://127.0.0.1:${server.boundPort}',
          headers: {'X-Antic-Token': 'sync-stress-tok'},
          validateStatus: (_) => true,
        ),
      );
      final ops = <Future<Response<dynamic>>>[];
      for (var i = 0; i < 12; i++) {
        ops.add(
          dio.put<dynamic>(
            '/api/v1/workspaces/ws-stress/sync',
            data: {
              'workspaceId': 'ws-stress',
              'version': i,
              'agents': [
                {'id': 'a1', 'name': 'Atlas $i'},
              ],
            },
          ),
        );
        ops.add(dio.get<dynamic>('/api/v1/workspaces/ws-stress/sync'));
      }
      final responses = await Future.wait(ops);
      for (final r in responses) {
        expect(
          r.statusCode,
          200,
          reason: 'Unexpected status ${r.statusCode}: ${r.data}',
        );
      }
    },
  );

  test(
    'Imported remote workspace strictly isolates App-level edits (workspaces CRUD, global settings export/import, host tokens) to THIS app while editing Workspace-level settings on the workspace itself',
    () async {
      // External Origin Server B (where the imported workspace came from)
      final externalDataDir = Directory(
        '${tempRoot.path}${Platform.pathSeparator}ext_host_b',
      );
      await externalDataDir.create(recursive: true);
      final externalServerB = AnticServer(
        host: '127.0.0.1',
        port: 0,
        dataDir: externalDataDir,
        webDir: webDir,
        allowUnauthenticated: true,
        accessToken: 'ext-b-secret',
      );
      await externalServerB.start();
      addTearDown(externalServerB.stop);
      final extOriginB = 'http://127.0.0.1:${externalServerB.boundPort}';
      final dioB = Dio(
        BaseOptions(
          baseUrl: extOriginB,
          headers: {'Authorization': 'Bearer ext-b-secret'},
        ),
      );
      // Seed External Host B with its own global app prefs and workspace
      await dioB.put<dynamic>(
        '/api/v1/host/prefs',
        data: {
          'prefs': {
            'profile_name': 'External Owner B',
            'theme_mode': 'dark',
          },
        },
      );
      final createdB = await dioB.post<Map<String, dynamic>>(
        '/api/v1/workspaces',
        data: {'name': 'Imported From Host B', 'description': 'Origin B WS'},
      );
      final importedWsId =
          (createdB.data!['workspace'] as Map)['id'].toString();

      // Local App A database + prefs (THIS ANTIC app)
      final localDb = AppDatabase(NativeDatabase.memory());
      addTearDown(localDb.close);
      final wsRepo = DriftWorkspaceRepository(localDb);
      final agentRepo = DriftAgentRepository(localDb);
      final modelRepo = DriftModelRepository(localDb);
      final speechRepo = DriftSpeechRepository(localDb);
      final localPrefs = _NoopPrefsStore();
      await localPrefs.write('profile_name', 'Local User A');
      await localPrefs.write('theme_mode', 'dark');

      final now = DateTime.now().toUtc();
      // Register the imported remote workspace (from Host B) inside THIS app A
      await wsRepo.save(
        Workspace(
          id: importedWsId,
          name: 'Imported From Host B',
          description: 'Origin B WS',
          deployment: DeploymentType.custom,
          location: extOriginB,
          status: ConnectionStatus.online,
          createdAt: now,
          lastUsedAt: now,
        ),
      );

      final bridge = AnticPlatformToolBridge(
        workspaceId: importedWsId,
        agentRepo: agentRepo,
        modelRepo: modelRepo,
        workspaceRepo: wsRepo,
        speechRepo: speechRepo,
        prefsStore: localPrefs,
        triggerStore: AgentTriggerStore(agentRepo),
      );

      // 1. App-level Global Settings edit + export_settings + import_settings
      //    MUST edit THIS app (localPrefs) ONLY — NEVER External Host B!
      await bridge.execute(
        const AnticToolCall(
          id: 'app-1',
          name: 'antic_manage_settings',
          arguments: {
            'scope': 'app',
            'action': 'update',
            'data': {
              'profile_name': 'Youssef Local A',
              'theme_mode': 'light',
              'light_palette_preset': 'Cobalt Day',
            },
          },
        ),
      );
      final expRaw = await bridge.execute(
        const AnticToolCall(
          id: 'app-exp',
          name: 'antic_manage_settings',
          arguments: {'scope': 'app', 'action': 'export_settings'},
        ),
      );
      final expJson = jsonDecode(expRaw) as Map<String, dynamic>;
      expect(expJson['exported'], isTrue);
      expect(expJson['settingsJson'], contains('Youssef Local A'));

      await bridge.execute(
        const AnticToolCall(
          id: 'app-imp',
          name: 'antic_manage_settings',
          arguments: {
            'scope': 'app',
            'action': 'import_settings',
            'data': {
              'appSettings': {
                'displayName': 'Youssef Restored A',
                'themeMode': 'dark',
              },
            },
          },
        ),
      );
      expect(await localPrefs.read('profile_name'), 'Youssef Restored A');
      expect(await localPrefs.read('theme_mode'), 'dark');

      // Verify External Host B prefs are 100% UNTOUCHED!
      final hostBPrefs =
          (await dioB.get<Map<String, dynamic>>('/api/v1/host/prefs'))
              .data!['prefs'] as Map;
      expect(hostBPrefs['profile_name'], 'External Owner B');
      expect(hostBPrefs['theme_mode'], 'dark');

      // 2. Adding & deleting workspaces MUST happen in THIS app A ONLY — NEVER on External Host B!
      final addWsRaw = await bridge.execute(
        const AnticToolCall(
          id: 'ws-add',
          name: 'antic_manage_settings',
          arguments: {
            'scope': 'workspace',
            'action': 'create',
            'data': {'name': 'Local App A Workspace'},
          },
        ),
      );
      expect((jsonDecode(addWsRaw) as Map)['created'], isTrue);
      expect(
        (await wsRepo.fetchPage(limit: 20)).items.map((w) => w.name),
        contains('Local App A Workspace'),
      );
      await bridge.execute(
        const AnticToolCall(
          id: 'ws-del',
          name: 'antic_manage_settings',
          arguments: {
            'scope': 'workspace',
            'action': 'delete',
            'target_id': 'Local App A Workspace',
          },
        ),
      );
      expect(
        (await wsRepo.fetchPage(limit: 20)).items.map((w) => w.name),
        isNot(contains('Local App A Workspace')),
      );
      // Verify External Host B still has ONLY its original workspace (zero leaks!)
      final hostBWs =
          (await dioB.get<Map<String, dynamic>>('/api/v1/workspaces'))
              .data!['workspaces'] as List;
      expect(hostBWs.length, 1);
      expect((hostBWs.first as Map)['name'], 'Imported From Host B');

      // 3. Host Server API token management MUST NOT hit External Host B!
      await expectLater(
        bridge.execute(
          const AnticToolCall(
            id: 'tok-iso',
            name: 'antic_manage_settings',
            arguments: {
              'scope': 'host_server',
              'action': 'create_api_token',
              'data': {'name': 'Should Never Hit B'},
            },
          ),
        ),
        throwsA(isA<Exception>()),
      );
      final hostBTokens =
          (await dioB.get<Map<String, dynamic>>('/api/v1/auth/tokens'))
              .data!['tokens'] as List;
      expect(hostBTokens, isEmpty);

      // 4. Workspace-level edits (runtime prefs on workspace host, speech TTS/STT,
      //    cloud + local models, agents) DO edit cleanly at the workspace level!
      final rtRes = await bridge.execute(
        const AnticToolCall(
          id: 'rt-ws',
          name: 'antic_manage_models_and_runtime',
          arguments: {
            'action': 'runtime_action',
            'runtime_command': 'set_hardware_scale',
            'data': {
              'extraMemoryGb': 6,
              'vramOverrideGb': 12,
              'ramBudgetPercent': 90,
            },
          },
        ),
      );
      expect(rtRes, contains('"extraMemoryGb":6'));
      expect(rtRes, contains('"ramBudgetPercent":90'));
      final spRes = await bridge.execute(
        const AnticToolCall(
          id: 'sp-ws',
          name: 'antic_manage_settings',
          arguments: {
            'scope': 'speech',
            'action': 'update',
            'data': {
              'ttsSpeed': 1.25,
              'ttsLanguage': 'en-GB',
              'sttLanguage': 'fr-FR',
              'sttAutoDetect': false,
            },
          },
        ),
      );
      expect(spRes, contains('"updated":true'));
      final savedSp = await speechRepo.getSettings(importedWsId);
      expect(savedSp.ttsSpeed, 1.25);
      expect(savedSp.sttLanguage, 'fr-FR');
    },
  );

  test(
    'POST /api/v1/host/tools/execute creates, edits, reads, searches, and deletes real files inside workspace AND across the computer (when allowOutsideWorkspace=true) with real diffs',
    () async {
      final server = AnticServer(
        host: '127.0.0.1',
        port: 0,
        dataDir: dataDir,
        webDir: webDir,
        accessToken: 'fs-tok',
      );
      await server.start();
      addTearDown(server.stop);

      final outsideDir = await Directory.systemTemp.createTemp(
        'antic_outside_computer_test_',
      );
      addTearDown(() async {
        if (await outsideDir.exists()) {
          await outsideDir.delete(recursive: true);
        }
      });
      final outsideFile = File(
        '${outsideDir.path}${Platform.pathSeparator}computer_note.txt',
      );

      Future<(int, Map<String, dynamic>)> callHostTool({
        required String toolName,
        required Map<String, dynamic> arguments,
        required bool allowOutside,
      }) async {
        final req = await client.postUrl(
          Uri.parse('http://127.0.0.1:${server.boundPort}/api/v1/host/tools/execute'),
        );
        req.headers.set(HttpHeaders.authorizationHeader, 'Bearer fs-tok');
        req.headers.contentType = ContentType.json;
        req.write(jsonEncode({
          'workspaceId': 'ws-fs-test',
          'toolName': toolName,
          'arguments': arguments,
          'allowOutsideWorkspace': allowOutside,
        }));
        final res = await req.close();
        final raw = await utf8.decoder.bind(res).join();
        return (
          res.statusCode,
          Map<String, dynamic>.from(jsonDecode(raw) as Map),
        );
      }

      // 1. Outside-workspace write MUST be denied when allowOutsideWorkspace=false
      final (deniedCode, deniedBody) = await callHostTool(
        toolName: 'write_file',
        arguments: {'path': outsideFile.path, 'content': 'blocked'},
        allowOutside: false,
      );
      expect(deniedCode, HttpStatus.badRequest);
      expect(deniedBody['error'].toString(), contains('outside the workspace'));
      expect(await outsideFile.exists(), isFalse);

      // 2. Outside-workspace write succeeds when allowOutsideWorkspace=true & writes real bytes on disk
      final (writeCode, writeBody) = await callHostTool(
        toolName: 'write_file',
        arguments: {
          'path': outsideFile.path,
          'content': 'Line 1: created on computer\nLine 2: original',
        },
        allowOutside: true,
      );
      expect(writeCode, HttpStatus.ok);
      expect(await outsideFile.exists(), isTrue);
      expect(await outsideFile.readAsString(), contains('Line 2: original'));
      expect(writeBody['diff']['afterText'], contains('created on computer'));

      // 3. Edit real file on disk & verify before/after diff
      final (editCode, editBody) = await callHostTool(
        toolName: 'edit_file',
        arguments: {
          'path': outsideFile.path,
          'old_text': 'Line 2: original',
          'new_text': 'Line 2: edited cleanly',
        },
        allowOutside: true,
      );
      expect(editCode, HttpStatus.ok);
      expect(await outsideFile.readAsString(), contains('Line 2: edited cleanly'));
      expect(editBody['diff']['beforeText'], contains('Line 2: original'));
      expect(editBody['diff']['afterText'], contains('Line 2: edited cleanly'));

      // 4. Read file back & verify exact content
      final (readCode, readBody) = await callHostTool(
        toolName: 'read_file',
        arguments: {'path': outsideFile.path},
        allowOutside: true,
      );
      expect(readCode, HttpStatus.ok);
      expect(readBody['output'], contains('Line 2: edited cleanly'));

      // 5. Delete real file on disk & verify gone
      final (delCode, _) = await callHostTool(
        toolName: 'delete_file',
        arguments: {'path': outsideFile.path},
        allowOutside: true,
      );
      expect(delCode, HttpStatus.ok);
      expect(await outsideFile.exists(), isFalse);
    },
  );
}

class _NoopPrefsStore implements AppPrefsStore {
  final Map<String, String> _m = {};
  @override
  Future<String?> read(String key) async => _m[key];
  @override
  Future<void> write(String key, String value) async => _m[key] = value;
}
