import 'dart:convert';
import 'dart:io';

import 'package:GoldenGate/connection/certificate_trust.dart';
import 'package:GoldenGate/connection/ogg_config.dart';
import 'package:GoldenGate/connection/ogg_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// Uses real TLS servers on localhost with throwaway self-signed certificates.
void main() {
  late Directory dir;
  late HttpServer server;
  late List<String?> logins;
  late OggConfig connection;

  Future<SecurityContext> certificate(String name) async {
    final result = await Process.run('openssl', [
      ...['req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-days', '1'],
      ...['-subj', '/CN=localhost', '-addext', 'subjectAltName=DNS:localhost'],
      ...['-keyout', '${dir.path}/$name.key', '-out', '${dir.path}/$name.crt'],
    ]);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    return SecurityContext()
      ..useCertificateChain('${dir.path}/$name.crt')
      ..usePrivateKey('${dir.path}/$name.key');
  }

  Future<HttpServer> serve(SecurityContext context, int port) async {
    final server = await HttpServer.bindSecure('localhost', port, context);
    server.listen((request) {
      logins.add(request.headers.value('authorization'));
      request.response
        ..write(jsonEncode({
          'response': {'status': 'running'}
        }))
        ..close();
    }, onError: (_) {});
    return server;
  }

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('ogg');
    logins = [];
    server = await serve(await certificate('own'), 0);
    connection = OggConfig(
      server: 'localhost',
      deployment: 'North',
      protocol: 'https',
      port: '${server.port}',
      username: 'monitor',
      password: 'secret',
      active: true,
    );
    HttpOverrides.global = PinnedCertificateOverrides(() => [connection]);
  });

  tearDown(() async {
    HttpOverrides.global = null;
    await server.close(force: true);
    dir.deleteSync(recursive: true);
  });

  Future<String> status() => connection.getStatusFor(OggType.extract, 'EXTN');
  final refused = throwsA(isA<OggException>()
      .having((e) => e.message, 'message', 'Certificate not trusted'));

  test('unknown certificate: refused before the login is sent', () async {
    await expectLater(status(), refused);
    expect(logins, isEmpty);
  });

  test('confirmed certificate: works', () async {
    final found = await untrustedCertificates('localhost', [server.port]);
    final openssl = await Process.run('openssl', [
      ...['x509', '-noout', '-fingerprint', '-sha256'],
      ...['-in', '${dir.path}/own.crt'],
    ]);
    expect('${openssl.stdout}'.trim(), endsWith(fingerprintOf(found.single)));
    expect(logins, isEmpty);

    connection.trustedCertificates = [fingerprintOf(found.single)];
    expect(await status(), 'running');
    expect(logins, hasLength(1));
  });

  test('another certificate on the same address: refused', () async {
    final found = await untrustedCertificates('localhost', [server.port]);
    connection.trustedCertificates = [fingerprintOf(found.single)];
    final port = server.port;
    await server.close(force: true);
    server = await serve(await certificate('attacker'), port);

    await expectLater(status(), refused);
    expect(logins, isEmpty);
  });

  test('a certificate counts only for the server it was confirmed for',
      () async {
    final found = await untrustedCertificates('localhost', [server.port]);
    final other = OggConfig(
      server: 'other.example',
      deployment: 'North',
      protocol: 'https',
      port: '${server.port}',
      username: '',
      password: '',
      active: true,
      trustedCertificates: [fingerprintOf(found.single)],
    );
    HttpOverrides.global =
        PinnedCertificateOverrides(() => [connection, other]);
    await expectLater(status(), refused);
  });
}
