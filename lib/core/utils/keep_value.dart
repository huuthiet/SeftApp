import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

final _last = Expando<Map<Object, Object?>>('keepValue');

extension KeepValueRef on WidgetRef {
  /// Like `watch(provider).value`, but while a *new* provider (e.g. a family
  /// with a new key: another month, week or period) has no value yet, returns
  /// the last value this widget saw under [slot]. Avoids a one-frame flash of
  /// empty content ("0đ", no events) when switching.
  T? watchKeep<T>(ProviderListenable<AsyncValue<T>> provider, Object slot) {
    final v = watch(provider);
    final cache = _last[this] ??= {};
    if (v.hasValue) {
      cache[slot] = v.value;
      return v.value;
    }
    return cache[slot] as T?;
  }
}
