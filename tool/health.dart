// Щоденна перевірка магазинів (.github/workflows/stores.yml):
//   dart run tool/health.dart
// Для кожного магазину шукає кілька популярних товарів. Магазин справний,
// якщо хоча б один пошук знайшов товари без помилки. Друкує звіт у Markdown;
// код виходу 1 — якщо якийсь магазин зламався.
//
// Частина магазинів не пускає сервери GitHub (вони за кордоном) і відповідає
// 403. Це не поломка програми: у звіті такі магазини позначені ⚪ і на
// результат не впливають.
// ignore_for_file: avoid_print
import 'dart:io';

import 'package:discount_finder/data/price_search.dart';
import 'package:discount_finder/data/store_sources.dart';
import 'package:discount_finder/domain/catalog.dart';
import 'package:http/http.dart' as http;

const queries = ['dualsense', 'logitech g102'];

Future<void> main() async {
  final client = http.Client();
  final sources = defaultSources(client);
  final found = <String, int>{for (final s in sources) s.storeId: 0};
  final errors = <String, List<String>>{};
  final messages = <String, Set<String>>{};
  for (final q in queries) {
    final r = await PriceSearch(sources).search(q);
    for (final o in r.offers) {
      found.update(o.storeId, (n) => n + 1);
    }
    for (final e in r.failedStores.entries) {
      errors.putIfAbsent(e.key, () => []).add(q);
      messages.putIfAbsent(e.key, () => {}).add('${e.value}');
    }
  }
  client.close();

  bool blocked(String id) =>
      (messages[id] ?? {}).isNotEmpty &&
      messages[id]!.every(RegExp(r'HTTP (401|403|429|451)').hasMatch);
  final broken = [
    for (final e in found.entries)
      if (e.value == 0 && !blocked(e.key)) e.key,
  ];
  print('| Магазин | Знайдено товарів | Помилки на запитах |');
  print('|---|---|---|');
  for (final e in found.entries) {
    final name = storeById(e.key)?.name ?? e.key;
    final mark = e.value > 0
        ? '✅'
        : blocked(e.key)
            ? '⚪'
            : '❌';
    final why = [
      ...?errors[e.key],
      if (messages[e.key] != null) '(${messages[e.key]!.join('; ')})',
    ].join(', ');
    print('| $mark $name | ${e.value} | $why |');
  }
  if (found.keys.any(blocked)) {
    print('\n⚪ — сайт не пускає сервери GitHub (вони за кордоном). '
        'Перевірте вручну: `dart run tool/search.dart dualsense`.');
  }
  if (broken.isNotEmpty) {
    print('\nНе працюють: ${broken.map((id) => storeById(id)?.name ?? id).join(', ')}. '
        'Найімовірніше, змінилася верстка сайту: перевірте селектори в '
        '`lib/data/store_sources.dart` і запустіть `dart run tool/search.dart dualsense`.');
  }
  exit(broken.isEmpty ? 0 : 1);
}
