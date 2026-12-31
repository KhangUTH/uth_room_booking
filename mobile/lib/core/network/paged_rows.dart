/// Read a consistent ordering past the PostgREST row limit. Callers need
/// the complete snapshot for calendar filters, counts and offline storage.
Future<List<Map<String, dynamic>>> readPagedRows(
  Future<List<Map<String, dynamic>>> Function(
    Map<String, dynamic>? cursor,
    int size,
  )
  fetch,
) async {
  const size = 100;
  final rows = <Map<String, dynamic>>[];
  while (true) {
    final page = await fetch(
      rows.lastOrNull,
      size,
    ).timeout(const Duration(seconds: 10));
    if (page.isNotEmpty &&
        rows.isNotEmpty &&
        page.last['id'] == rows.last['id']) {
      throw StateError('Cursor did not advance');
    }
    rows.addAll(page);
    if (page.length < size) return rows;
  }
}
