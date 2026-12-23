import 'package:flutter/material.dart';

import '../connection/ogg_config.dart';
import '../connection/ogg_service.dart';
import 'custom_data_cell.dart';

/// The processes of one type with status, lag and rate.
class OggListWidget extends StatefulWidget {
  const OggListWidget({
    super.key,
    required this.type,
    required this.config,
    required this.generation,
  });

  final OggType type;
  final OggConfig config;
  final int generation;

  @override
  State<OggListWidget> createState() => _OggListWidgetState();
}

class _OggListWidgetState extends State<OggListWidget> {
  late Future<List<String>> _names = _load();

  Future<List<String>> _load() => widget.config.getUnitNames(widget.type);

  @override
  void didUpdateWidget(OggListWidget old) {
    super.didUpdateWidget(old);
    if (old.generation != widget.generation) _names = _load();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<String>>(
        future: _names,
        builder: (context, snapshot) {
          final title = widget.type.title;
          if (snapshot.hasError) {
            return ListTile(title: Text('$title: ${snapshot.error}'));
          }
          final names = snapshot.data;
          if (names == null) return ListTile(title: Text('Loading $title...'));
          if (names.isEmpty) return ListTile(title: Text('$title: none'));
          return ExpansionTile(
            title: Text(title),
            children: [
              const Row(
                children: [
                  HeaderCell(text: 'Name'),
                  HeaderCell(text: 'Status'),
                  HeaderCell(text: 'Lag (s)'),
                  HeaderCell(text: 'Ops/min'),
                ],
              ),
              for (final name in names)
                _ProcessRow(
                  key: ValueKey(name),
                  type: widget.type,
                  name: name,
                  config: widget.config,
                  generation: widget.generation,
                ),
            ],
          );
        },
      );
}

class _ProcessRow extends StatefulWidget {
  const _ProcessRow({
    super.key,
    required this.type,
    required this.name,
    required this.config,
    required this.generation,
  });

  final OggType type;
  final String name;
  final OggConfig config;
  final int generation;

  @override
  State<_ProcessRow> createState() => _ProcessRowState();
}

class _ProcessRowState extends State<_ProcessRow> {
  late List<Future<String>> _values = _load();

  List<Future<String>> _load() => [
        widget.config.getStatusFor(widget.type, widget.name),
        widget.config.getLagFor(widget.type, widget.name),
        widget.config.getThroughputFor(widget.type, widget.name),
      ];

  @override
  void didUpdateWidget(_ProcessRow old) {
    super.didUpdateWidget(old);
    if (old.generation != widget.generation) _values = _load();
  }

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CustomDataCell(text: widget.name),
            // One future per cell: if one call fails, the others still show.
            for (final value in _values)
              FutureBuilder<String>(
                future: value,
                builder: (context, snapshot) => CustomDataCell(
                  text: snapshot.hasError
                      ? '${snapshot.error}'
                      : snapshot.data ?? '...',
                ),
              ),
          ],
        ),
      );
}
