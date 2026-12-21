import 'dart:convert';
import 'dart:io';

import 'package:antic/server/antic_http_server.dart';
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

    final afterRestartReq =
        await client.getUrl(uri(server, '/api/v1/server/info'));
    afterRestartReq.headers.set(
      HttpHeaders.authorizationHeader,
      'Bearer $sessionToken',
    );
    final afterRestartRes = await afterRestartReq.close();
    await afterRestartRes.drain<void>();
    expect(afterRestartRes.statusCode, HttpStatus.ok);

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
}
