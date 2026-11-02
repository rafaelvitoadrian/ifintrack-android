/// Bounded, single-flight cache. Clearing it also fences off old responses.
class RequestCache<T> {
  RequestCache({this.ttl = const Duration(seconds: 60), this.capacity = 6});
  final Duration ttl;
  final int capacity;
  final _values = <String, ({DateTime at, T value})>{};
  final _pending = <String, Future<T>>{};
  final _versions = <String, int>{};
  int _generation = 0;

  T? peek(String key) {
    final entry = _values[key];
    return entry != null && DateTime.now().difference(entry.at) <= ttl
        ? entry.value
        : null;
  }

  Future<T> load(String key, Future<T> Function() fetch, {bool force = false}) {
    if (!force) {
      final cached = peek(key);
      if (cached != null) return Future.value(cached);
    }
    final pending = _pending[key];
    if (pending != null) return pending;
    final generation = _generation;
    final version = _versions[key] ?? 0;
    late final Future<T> task;
    task = Future<T>.sync(fetch).then((value) {
      if (generation == _generation && version == (_versions[key] ?? 0)) {
        _values.remove(key);
        _values[key] = (at: DateTime.now(), value: value);
        while (_values.length > capacity) {
          _values.remove(_values.keys.first);
        }
      }
      return value;
    }).whenComplete(() {
      if (identical(_pending[key], task)) _pending.remove(key);
    });
    _pending[key] = task;
    return task;
  }

  void invalidate(String key) {
    _values.remove(key);
    _pending.remove(key);
    _versions[key] = (_versions[key] ?? 0) + 1;
  }

  void clear() {
    _generation++;
    _values.clear();
    _pending.clear();
    _versions.clear();
  }
}
