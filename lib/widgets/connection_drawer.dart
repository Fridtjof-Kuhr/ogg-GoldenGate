import 'package:flutter/material.dart';
import 'package:hive/hive.dart';

import '../connection/ogg_config.dart';
import 'ogg_form_dialog.dart';

class ConnectionDrawer extends StatefulWidget {
  const ConnectionDrawer({
    super.key,
    required this.connectionsBox,
    required this.onChanged,
  });

  final Box<OggConfig> connectionsBox;
  final VoidCallback onChanged;

  @override
  State<ConnectionDrawer> createState() => _ConnectionDrawerState();
}

class _ConnectionDrawerState extends State<ConnectionDrawer> {
  Box<OggConfig> get _box => widget.connectionsBox;

  void _changed() {
    if (mounted) setState(() {});
    widget.onChanged();
  }

  // Keys are used instead of list positions: positions move when a connection
  // is deleted, keys do not.
  Future<void> _edit(dynamic key) async {
    final updated = await showConnectionDialog(context, _box.get(key));
    if (updated == null) return;
    if (key == null) {
      await _box.add(updated);
    } else {
      await _box.put(key, updated);
    }
    _changed();
  }

  Future<void> _delete(dynamic key, OggConfig connection) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete connection to ${connection.server}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _box.delete(key);
    _changed();
  }

  Future<void> _toggleVisible(dynamic key, OggConfig connection) async {
    connection.active = !connection.active;
    await _box.put(key, connection);
    _changed();
  }

  @override
  Widget build(BuildContext context) => Drawer(
        child: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  children: [
                    for (final key in _box.keys) _tile(key, _box.get(key)!),
                  ],
                ),
              ),
              ListTile(
                leading: const Icon(Icons.add),
                title: const Text('Add connection'),
                onTap: () => _edit(null),
              ),
            ],
          ),
        ),
      );

  Widget _tile(dynamic key, OggConfig connection) => ListTile(
        title: Text(connection.server),
        subtitle: Text('Port: ${connection.port}'),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.edit),
              tooltip: 'Edit',
              onPressed: () => _edit(key),
            ),
            IconButton(
              icon: const Icon(Icons.delete),
              tooltip: 'Delete',
              onPressed: () => _delete(key, connection),
            ),
            IconButton(
              icon: Icon(
                  connection.active ? Icons.visibility : Icons.visibility_off),
              tooltip: connection.active ? 'Hide' : 'Show',
              onPressed: () => _toggleVisible(key, connection),
            ),
          ],
        ),
      );
}
