class IdGenerator {
  int _next = 0;

  /// How many ids have been issued. Restoring this keeps later ids from
  /// colliding with records loaded from the database.
  int get issued => _next;

  void restore(int issued) {
    if (issued >= _next) _next = issued;
  }

  String next(String prefix) {
    _next += 1;
    return '$prefix-$_next';
  }
}
