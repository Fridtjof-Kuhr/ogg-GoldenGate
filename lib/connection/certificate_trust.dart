import 'dart:io';

import 'package:crypto/crypto.dart';

import 'ogg_config.dart';

/// SHA-256 fingerprint in the notation of `openssl x509 -fingerprint -sha256`.
String fingerprintOf(X509Certificate certificate) => sha256
    .convert(certificate.der)
    .bytes
    .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
    .join(':');

/// Keeps the normal certificate check and accepts a certificate the system does
/// not trust only if the user has confirmed exactly this one for this server.
class PinnedCertificateOverrides extends HttpOverrides {
  PinnedCertificateOverrides(this.connections);

  final Iterable<OggConfig> Function() connections;

  bool isTrusted(X509Certificate certificate, String host, int port) {
    final fingerprint = fingerprintOf(certificate);
    return connections().any((c) =>
        c.server.toLowerCase() == host.toLowerCase() &&
        c.ports.contains(port) &&
        c.trustedCertificates.contains(fingerprint));
  }

  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)..badCertificateCallback = isTrusted;
}

/// Certificates of [host] that the system does not trust. Only the TLS
/// handshake is done; no request and no credentials are sent.
Future<List<X509Certificate>> untrustedCertificates(
  String host,
  List<int> ports, {
  Duration timeout = const Duration(seconds: 10),
}) async {
  final found = <String, X509Certificate>{};
  for (final port in ports) {
    final socket = await SecureSocket.connect(
      host,
      port,
      timeout: timeout,
      onBadCertificate: (certificate) {
        found[fingerprintOf(certificate)] = certificate;
        return true;
      },
    );
    socket.destroy();
  }
  return found.values.toList();
}
