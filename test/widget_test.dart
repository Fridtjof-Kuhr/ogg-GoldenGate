import 'dart:convert';
import 'dart:io';

import 'package:GoldenGate/connection/ogg_config.dart';
import 'package:GoldenGate/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

OggConfig connection(String server, {String protocol = 'https'}) => OggConfig(
      server: server,
      deployment: '',
      protocol: protocol,
      port: '9001',
      username: 'user-$server',
      password: 'secret-$server',
      active: true,
    );

/// The format written by versions before trustedCertificates existed.
class OldAdapter extends TypeAdapter<OggConfig> {
  @override
  final typeId = 0;

  @override
  OggConfig read(BinaryReader reader) => throw UnimplementedError();

  @override
  void write(BinaryWriter writer, OggConfig c) {
    final fields = [
      ...[c.server, c.deployment, c.protocol, c.port],
      ...[c.username, c.password, c.active],
    ];
    writer.writeByte(fields.length);
    for (final (i, value) in fields.indexed) {
      writer
        ..writeByte(i)
        ..write(value);
    }
  }
}

void main() {
  late Directory dir;
  late Box<OggConfig> box;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('ogg');
    Hive.init(dir.path);
    Hive.registerAdapter(OggConfigAdapter(), override: true);
    // In memory: file access does not finish inside testWidgets.
    box = await Hive.openBox<OggConfig>('test', bytes: utf8.encode(''));
  });

  tearDown(() async {
    await Hive.close();
    dir.deleteSync(recursive: true);
  });

  Future<void> openMenu(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    await tester.pumpWidget(GoldenGateApp(connectionsBox: box));
    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
  }

  Finder field(String label) => find.widgetWithText(TextFormField, label);
  String textOf(WidgetTester tester, String label) =>
      tester.widget<TextFormField>(field(label)).controller!.text;

  test('connections saved by older versions can still be read', () async {
    Hive.registerAdapter(OldAdapter(), override: true);
    final old = await Hive.openBox<OggConfig>('old');
    await old.add(connection('A'));
    await old.close();
    Hive.registerAdapter(OggConfigAdapter(), override: true);
    final read = (await Hive.openBox<OggConfig>('old')).values.single;
    expect((read.server, read.password), ('A', 'secret-A'));
    expect(read.trustedCertificates, isEmpty);
  });

  testWidgets('after a delete, edit opens and saves the right connection',
      (tester) async {
    for (final name in ['A', 'B', 'C']) {
      await box.add(connection(name));
    }
    await openMenu(tester);

    await tester.tap(find.byTooltip('Delete').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(box.length, 3);

    await tester.tap(find.byTooltip('Delete').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(box.values.map((c) => c.server), ['B', 'C']);

    await tester.tap(find.byTooltip('Edit').last);
    await tester.pumpAndSettle();
    expect(textOf(tester, 'Host (name or IP)'), 'C');
    await tester.enterText(field('Host (name or IP)'), 'C2');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(box.values.map((c) => c.server), ['B', 'C2']);
  });

  testWidgets('a cancelled edit leaves no password in a new connection',
      (tester) async {
    await box.add(connection('A'));
    await openMenu(tester);
    await tester.tap(find.byTooltip('Edit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add connection'));
    await tester.pumpAndSettle();
    expect(textOf(tester, 'Host (name or IP)'), '');
    expect(textOf(tester, 'Password'), '');

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Port 1 to 65534'), findsOneWidget);
    expect(box.length, 1);
  });

  testWidgets('editing keeps protocol, visibility and confirmed certificates',
      (tester) async {
    await box.add(connection('A', protocol: 'http')..active = false);
    await box.add(connection('B')..trustedCertificates = ['AB:CD']);
    await openMenu(tester);
    for (final row in [0, 1]) {
      await tester.tap(find.byTooltip('Edit').at(row));
      await tester.pumpAndSettle();
      await tester.enterText(field('Username'), 'new');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
    }
    final [a, b] = box.values.toList();
    expect((a.username, a.protocol, a.active), ('new', 'http', false));
    expect(b.trustedCertificates, ['AB:CD']);

    await tester.tap(find.byTooltip('Edit').at(1));
    await tester.pumpAndSettle();
    await tester.enterText(field('Host (name or IP)'), 'elsewhere');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(box.values.last.trustedCertificates, isEmpty);
  });

  testWidgets(
      'one failing call does not hide the other values, and the data '
      'is loaded again after 90 seconds', (tester) async {
    await box.add(connection('A'));
    var lists = 0;
    var status = 'running';
    await http.runWithClient(() async {
      await tester.binding.setSurfaceSize(const Size(800, 1200));
      await tester.pumpWidget(GoldenGateApp(connectionsBox: box));
      expect(lists, 0);
      await tester.tap(find.text('A (Port: 9001)'));
      await tester.pumpAndSettle();
      expect(find.text('DistPaths: HTTP 500'), findsOneWidget);
      expect(find.text('Replicats: none'), findsOneWidget);
      await tester.tap(find.text('Extracts'));
      await tester.pumpAndSettle();
      expect(find.text('EXTN'), findsOneWidget);
      expect(find.text('running'), findsOneWidget);
      expect(find.text('HTTP 403'), findsNWidgets(2));
      expect(lists, 1);

      status = 'stopped';
      await tester.pump(refreshInterval);
      await tester.pumpAndSettle();
      expect(lists, 2);
      expect(find.text('stopped'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
        () => MockClient((request) async {
              http.Response ok(Object response) =>
                  http.Response(jsonEncode({'response': response}), 200);
              final path = request.url.path;
              if (path.endsWith('/extracts')) {
                lists++;
                return ok({
                  'items': [
                    {'name': 'EXTN'}
                  ]
                });
              }
              if (path.endsWith('/replicats')) return ok({'items': []});
              if (path.endsWith('/EXTN')) return ok({'status': status});
              return http.Response('', path.endsWith('/command') ? 403 : 500);
            }));
  });
}
