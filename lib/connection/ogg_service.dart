import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'ogg_config.dart';
import 'operation_utils.dart';

enum OggType {
  extract('Extracts', 'adminsrvr', 'extracts'),
  distpath('DistPaths', 'distsrvr', 'sources'),
  replicat('Replicats', 'adminsrvr', 'replicats');

  const OggType(this.title, this.service, this.resource);

  final String title;
  final String service;
  final String resource;
}

/// A failed call, with a message short enough for a table cell.
class OggException implements Exception {
  const OggException(this.message);

  final String message;

  @override
  String toString() => message;
}

const _timeout = Duration(seconds: 15);
const _notAvailable = 'n/a';

extension OggService on OggConfig {
  Future<List<String>> getUnitNames(OggType type) async {
    final response = await _call(type);
    final items = response['items'];
    if (items is! List) throw const OggException('Unexpected response');
    return [
      for (final item in items)
        if (item is Map && item['name'] != null) item['name'].toString(),
    ];
  }

  Future<String> getStatusFor(OggType type, String name) async {
    final response = await _call(type, name: name);
    return response['status']?.toString() ?? _notAvailable;
  }

  /// Lag in seconds. GoldenGate leaves the value out if nothing was processed.
  Future<String> getLagFor(OggType type, String name) async {
    if (type == OggType.distpath) {
      final response = await _call(type, name: name, action: 'info');
      return response['lag']?.toString() ?? _notAvailable;
    }
    final response = await _call(type,
        name: name,
        action: 'command',
        body: {'command': 'GETLAG', 'isReported': true});
    final data = response['replyData'];
    final lag = data is Map ? data['lagResult'] : null;
    if (lag is! Map) return _notAvailable;
    final value =
        type == OggType.extract ? lag['lastRecordLag'] : lag['lowWatermarkLag'];
    return value?.toString() ?? _notAvailable;
  }

  /// Operations per minute.
  Future<String> getThroughputFor(OggType type, String name) async {
    if (type == OggType.distpath) {
      final response = await _call(type, name: name, action: 'stats');
      final hourly = response['tableStatsHourly'];
      if (hourly is! List) return _notAvailable;
      final sent = hourly.fold<num>(
          0, (total, e) => total + (e is Map ? e['lcrSent'] ?? 0 : 0));
      return (sent / 60).toStringAsFixed(2);
    }
    final response = await _call(type, name: name, action: 'command', body: {
      'command': 'STATS',
      'arguments': 'reportrate min total totalsonly *.*',
    });
    return OperationUtils.totalOperationsPerMinute(response['reply'].toString())
        .toStringAsFixed(2);
  }

  /// Calls the REST API and returns the `response` object of the answer.
  Future<Map<String, dynamic>> _call(
    OggType type, {
    String? name,
    String? action,
    Map<String, Object>? body,
  }) async {
    final base = buildUrl(
      protocol: protocol,
      server: server,
      port: port,
      deployment: deployment,
      service: type.service,
    );
    final url = Uri.parse([
      base,
      type.resource,
      if (name != null) Uri.encodeComponent(name),
      if (action != null) action,
    ].join('/'));

    try {
      final answer = await (body == null
              ? http.get(url, headers: getHeaders())
              : http.post(url, headers: getHeaders(), body: jsonEncode(body)))
          .timeout(_timeout);
      if (answer.statusCode != 200) {
        throw OggException(answer.statusCode == 401
            ? 'Login failed (401)'
            : 'HTTP ${answer.statusCode}');
      }
      final json = jsonDecode(utf8.decode(answer.bodyBytes));
      if (json is Map && json['response'] is Map<String, dynamic>) {
        return json['response'] as Map<String, dynamic>;
      }
      throw const OggException('Unexpected response');
    } on TimeoutException {
      throw const OggException('Timeout');
    } on HandshakeException {
      throw const OggException('Certificate not trusted');
    } on FormatException {
      throw const OggException('Unexpected response');
    } on SocketException {
      throw const OggException('Not reachable');
    } on http.ClientException {
      throw const OggException('Not reachable');
    }
  }
}
