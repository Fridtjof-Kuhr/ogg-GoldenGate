import 'dart:convert';
import 'dart:io';

import 'package:GoldenGate/connection/ogg_config.dart';
import 'package:GoldenGate/connection/ogg_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

OggConfig connection({String deployment = ''}) => OggConfig(
      server: 'gg.example',
      deployment: deployment,
      protocol: 'https',
      port: '9001',
      username: 'monitor',
      password: 'secret',
      active: true,
    );

/// Runs [body] against a server that always answers with [response].
Future<(T, List<http.Request>)> against<T>(
    Object? response, Future<T> Function() body) async {
  final requests = <http.Request>[];
  final result = await http.runWithClient(
    body,
    () => MockClient((request) async {
      requests.add(request);
      return http.Response(jsonEncode({'response': response}), 200);
    }),
  );
  return (result, requests);
}

Matcher failsWith(String message) =>
    throwsA(isA<OggException>().having((e) => e.message, 'message', message));

void main() {
  group('names', () {
    test('are read from the list', () async {
      final (names, requests) = await against({
        'items': [
          {'name': 'EXTN'},
          {'name': 'EXTS'},
        ]
      }, () => connection().getUnitNames(OggType.extract));
      expect(names, ['EXTN', 'EXTS']);
      expect('${requests.single.url}',
          'https://gg.example:9001/services/v2/extracts');
    });

    test('an error is an error, not a process name', () async {
      await http.runWithClient(
        () => expectLater(connection().getUnitNames(OggType.extract),
            failsWith('Login failed (401)')),
        () => MockClient((_) async => http.Response('', 401)),
      );
    });

    test('an empty list stays empty', () async {
      final (names, _) = await against(
          {'items': []}, () => connection().getUnitNames(OggType.replicat));
      expect(names, isEmpty);
    });
  });

  group('distribution path', () {
    test('status asks for the path itself', () async {
      final (status, requests) = await against({'status': 'running'},
          () => connection().getStatusFor(OggType.distpath, 'DPNS'));
      expect(status, 'running');
      expect('${requests.single.url}',
          'https://gg.example:9002/services/v2/sources/DPNS');
    });

    test('uses the reverse proxy address with a deployment', () async {
      final (_, requests) = await against(
          {'lag': 3},
          () => connection(deployment: 'North')
              .getLagFor(OggType.distpath, 'DPNS'));
      expect(
          '${requests.single.url}',
          'https://gg.example:9001/services/North/distsrvr/v2'
              '/sources/DPNS/info');
    });

    test('rate without hourly statistics is n/a', () async {
      final (rate, _) = await against({'lcrSent': 0, 'lcrReceived': 0},
          () => connection().getThroughputFor(OggType.distpath, 'DPNS'));
      expect(rate, 'n/a');
    });
  });

  group('extract and replicat', () {
    test('lag per type', () async {
      final data = {
        'reply': '',
        'replyData': {
          'lagResult': {'lastRecordLag': 4, 'lowWatermarkLag': 7}
        }
      };
      final (extract, _) = await against(
          data, () => connection().getLagFor(OggType.extract, 'EXTN'));
      final (replicat, _) = await against(
          data, () => connection().getLagFor(OggType.replicat, 'REPN'));
      expect((extract, replicat), ('4', '7'));
    });

    test('lag is n/a if nothing was processed yet', () async {
      final (lag, _) = await against({
        'reply': '',
        'replyData': {
          'lagResult': {'recordsProcessed': false}
        }
      }, () => connection().getLagFor(OggType.extract, 'EXTN'));
      expect(lag, 'n/a');
    });

    test('small rates are not cut to 0', () async {
      final (rate, _) = await against({
        'reply': [
          'Total inserts/minute            0.40',
          'Total updates/minute            0.50',
          'Total deletes/minute            0.00',
        ]
      }, () => connection().getThroughputFor(OggType.extract, 'EXTN'));
      expect(rate, '0.90');
    });
  });

  group('failures', () {
    for (final (name, handler, message) in [
      ('server error', (_) async => http.Response('', 503), 'HTTP 503'),
      (
        'no JSON',
        (_) async => http.Response('<html>', 200),
        'Unexpected response'
      ),
      (
        'offline',
        (_) async => throw const SocketException('x'),
        'Not reachable'
      ),
    ]) {
      test(name, () async {
        await http.runWithClient(
          () => expectLater(connection().getStatusFor(OggType.extract, 'EXTN'),
              failsWith(message)),
          () => MockClient(handler),
        );
      });
    }
  });
}
