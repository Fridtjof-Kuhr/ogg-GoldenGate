import 'dart:convert';

import 'package:hive/hive.dart';

part 'ogg_config.g.dart';

/// Base URL of a GoldenGate service.
///
/// With a [deployment] the services sit behind a reverse proxy on one port.
/// Without it every service has its own port, and the Distribution Service is
/// expected on the port after the Administration Service.
String buildUrl({
  required String protocol,
  required String server,
  required String port,
  required String deployment,
  String service = 'adminsrvr',
}) {
  if (deployment.isNotEmpty) {
    return '$protocol://$server:$port/services/$deployment/$service/v2';
  }
  if (service == 'distsrvr') {
    port = (int.parse(port) + 1).toString();
  }
  return '$protocol://$server:$port/services/v2';
}

@HiveType(typeId: 0)
class OggConfig extends HiveObject {
  @HiveField(0)
  String server;
  @HiveField(1)
  String deployment;
  @HiveField(2)
  String protocol;
  @HiveField(3)
  String port;
  @HiveField(4)
  String username;
  @HiveField(5)
  String password;
  @HiveField(6)
  bool active;

  /// SHA-256 fingerprints of certificates the user has confirmed for this
  /// connection. Only needed for certificates the system does not trust.
  @HiveField(7, defaultValue: <String>[])
  List<String> trustedCertificates;

  OggConfig({
    required this.server,
    required this.deployment,
    required this.protocol,
    required this.port,
    required this.username,
    required this.password,
    required this.active,
    this.trustedCertificates = const [],
  });

  /// Ports this connection talks to.
  List<int> get ports {
    final first = int.parse(port);
    return deployment.isNotEmpty ? [first] : [first, first + 1];
  }

  Map<String, String> getHeaders() {
    return {
      'Content-Type': 'application/json',
      'Authorization':
          "Basic ${base64Encode(utf8.encode('$username:$password'))}",
    };
  }
}
