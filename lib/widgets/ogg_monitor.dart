import 'package:flutter/material.dart';

import '../connection/ogg_config.dart';
import '../connection/ogg_service.dart';
import 'ogg_list_widget.dart';

/// All visible connections. Data is loaded when a tile is opened and again
/// whenever [generation] changes.
class OggMonitor extends StatelessWidget {
  const OggMonitor({
    super.key,
    required this.connections,
    required this.generation,
  });

  final List<OggConfig> connections;
  final int generation;

  @override
  Widget build(BuildContext context) {
    if (connections.isEmpty) {
      return const Center(child: Text('Add a connection in the menu.'));
    }
    return ListView(
      children: [
        for (final connection in connections)
          ExpansionTile(
            key: ValueKey(connection.key),
            title: Text('${connection.server} (Port: ${connection.port})'),
            children: [
              for (final type in OggType.values)
                OggListWidget(
                  type: type,
                  config: connection,
                  generation: generation,
                ),
            ],
          ),
      ],
    );
  }
}
