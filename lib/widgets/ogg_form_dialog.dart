import 'package:flutter/material.dart';

import '../connection/certificate_trust.dart';
import '../connection/ogg_config.dart';

/// Asks for a connection; [initial] is null for a new one. Returns null if the
/// dialog was cancelled.
Future<OggConfig?> showConnectionDialog(
        BuildContext context, OggConfig? initial) =>
    showDialog<OggConfig>(
      context: context,
      builder: (_) => ConnectionDialog(initial: initial),
    );

class ConnectionDialog extends StatefulWidget {
  const ConnectionDialog({super.key, this.initial});

  final OggConfig? initial;

  @override
  State<ConnectionDialog> createState() => _ConnectionDialogState();
}

class _ConnectionDialogState extends State<ConnectionDialog> {
  final _form = GlobalKey<FormState>();
  late final _server = TextEditingController(text: widget.initial?.server);
  late final _deployment =
      TextEditingController(text: widget.initial?.deployment);
  late final _port = TextEditingController(text: widget.initial?.port);
  late final _username = TextEditingController(text: widget.initial?.username);
  late final _password = TextEditingController(text: widget.initial?.password);
  late bool _https = widget.initial?.protocol != 'http';
  late List<String> _trusted = [...?widget.initial?.trustedCertificates];
  bool _checking = false;
  String? _certificateMessage;

  @override
  void dispose() {
    for (final c in [_server, _deployment, _port, _username, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  OggConfig get _config => OggConfig(
        server: _server.text.trim(),
        deployment: _deployment.text.trim(),
        protocol: _https ? 'https' : 'http',
        port: _port.text.trim(),
        username: _username.text.trim(),
        password: _password.text,
        active: widget.initial?.active ?? true,
        trustedCertificates: _https ? _trusted : const [],
      );

  /// A confirmed certificate belongs to one server only.
  void _serverChanged(String _) {
    if (_trusted.isEmpty && _certificateMessage == null) return;
    setState(() {
      _trusted = [];
      _certificateMessage = null;
    });
  }

  Future<void> _checkCertificate() async {
    if (!_form.currentState!.validate()) return;
    final config = _config;
    setState(() => _checking = true);
    String message;
    var trusted = <String>[];
    try {
      final unknown = await untrustedCertificates(config.server, config.ports);
      if (!mounted) return;
      if (unknown.isEmpty) {
        message = 'Trusted by the system';
      } else {
        final accepted = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Unknown certificate'),
            content: SingleChildScrollView(
              child: SelectableText([
                'Compare the SHA-256 fingerprint with the one on your '
                    'GoldenGate server. If it differs, someone may be '
                    'intercepting the connection.',
                for (final c in unknown)
                  '${c.subject}\nvalid until ${c.endValidity.toLocal()}\n'
                      '${fingerprintOf(c)}',
              ].join('\n\n')),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Trust'),
              ),
            ],
          ),
        );
        if (accepted == true) trusted = unknown.map(fingerprintOf).toList();
        message = accepted == true ? 'Confirmed by you' : 'Not trusted';
      }
    } catch (_) {
      message = 'Server not reachable';
      trusted = _trusted;
    }
    if (!mounted) return;
    setState(() {
      _checking = false;
      _trusted = trusted;
      _certificateMessage = message;
    });
  }

  String? _validatePort(String? value) {
    final port = int.tryParse(value?.trim() ?? '');
    return port == null || port < 1 || port > 65534 ? 'Port 1 to 65534' : null;
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('OGG Connection'),
        content: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _server,
                  autocorrect: false,
                  onChanged: _serverChanged,
                  decoration:
                      const InputDecoration(labelText: 'Host (name or IP)'),
                  validator: (value) =>
                      RegExp(r'^[^\s/:@?#]+$').hasMatch(value?.trim() ?? '')
                          ? null
                          : 'Host only, without https:// and port',
                ),
                TextFormField(
                  controller: _deployment,
                  autocorrect: false,
                  onChanged: _serverChanged,
                  decoration: const InputDecoration(
                      labelText: 'Deployment (with reverse proxy)'),
                ),
                TextFormField(
                  controller: _port,
                  keyboardType: TextInputType.number,
                  onChanged: _serverChanged,
                  decoration: const InputDecoration(labelText: 'Port'),
                  validator: _validatePort,
                ),
                SwitchListTile(
                  title: const Text('Use HTTPS'),
                  subtitle: _https
                      ? null
                      : const Text('The password is sent unencrypted.'),
                  value: _https,
                  onChanged: (value) => setState(() => _https = value),
                  contentPadding: EdgeInsets.zero,
                ),
                if (_https)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Check certificate'),
                    subtitle: Text(_certificateMessage ??
                        (_trusted.isEmpty
                            ? 'For self-signed certificates'
                            : 'Confirmed by you')),
                    trailing: _checking
                        ? const SizedBox.square(
                            dimension: 24, child: CircularProgressIndicator())
                        : const Icon(Icons.verified_user_outlined),
                    onTap: _checking ? null : _checkCertificate,
                  ),
                TextFormField(
                  controller: _username,
                  autocorrect: false,
                  decoration: const InputDecoration(labelText: 'Username'),
                ),
                TextFormField(
                  controller: _password,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Password'),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              if (_form.currentState!.validate()) {
                Navigator.of(context).pop(_config);
              }
            },
            child: const Text('Save'),
          ),
        ],
      );
}
