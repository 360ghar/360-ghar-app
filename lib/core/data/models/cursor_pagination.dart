/// Cursors are opaque and valid only for the query that produced them.
mixin CursorPagination {
  bool get hasMore;
  String? get nextCursor;

  bool get hasMorePages => nextPageCursor() != null;

  String? nextPageCursor([Set<String> consumed = const {}]) {
    final token = nextCursor;
    if (!hasMore || token == null || token.isEmpty || consumed.contains(token)) return null;
    return token;
  }
}
