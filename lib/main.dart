import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'connection/certificate_trust.dart';
import 'connection/ogg_config.dart';
import 'secure_storage_util.dart';
import 'widgets/connection_drawer.dart';
import 'widgets/ogg_monitor.dart';

const refreshInterval = Duration(seconds: 90);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Hive.initFlutter();
  Hive.registerAdapter(OggConfigAdapter());
  final box = await Hive.openBox<OggConfig>(
    'connections',
    encryptionCipher: HiveAesCipher(await getEncryptionKey()),
  );
  HttpOverrides.global = PinnedCertificateOverrides(() => box.values);
  runApp(GoldenGateApp(connectionsBox: box));
}

class GoldenGateApp extends StatelessWidget {
  const GoldenGateApp({super.key, required this.connectionsBox});

  final Box<OggConfig> connectionsBox;

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        home: HomeScreen(connectionsBox: connectionsBox),
      );
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.connectionsBox});

  final Box<OggConfig> connectionsBox;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Timer? _timer;

  /// Raised to make the monitor load everything again.
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(refreshInterval, (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _refresh() => setState(() => _generation++);

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('GoldenGate')),
        drawer: ConnectionDrawer(
          connectionsBox: widget.connectionsBox,
          onChanged: _refresh,
        ),
        body: Container(
          decoration: const BoxDecoration(
            image: DecorationImage(
              image: AssetImage('assets/Cycles.jpg'),
              fit: BoxFit.cover,
            ),
          ),
          child: OggMonitor(
            connections: widget.connectionsBox.values
                .where((connection) => connection.active)
                .toList(),
            generation: _generation,
          ),
        ),
      );
}
