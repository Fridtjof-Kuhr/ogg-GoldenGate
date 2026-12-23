class OperationUtils {
  /// Sum of inserts, updates and deletes per minute in the text report of the
  /// GoldenGate `STATS` command.
  static double totalOperationsPerMinute(String report) =>
      ['inserts', 'updates', 'deletes']
          .map((operation) => _ratePerMinute(operation, report))
          .fold(0, (total, rate) => total + rate);

  static double _ratePerMinute(String operation, String report) {
    final match = RegExp('Total $operation/minute\\s+(\\d+(?:\\.\\d+)?)')
        .firstMatch(report);
    return match == null ? 0 : double.parse(match.group(1)!);
  }
}
