// Жива перевірка пошуку: dart run tool/search.dart dualsense
// ignore_for_file: avoid_print
import 'package:discount_finder/data/price_search.dart';
import 'package:discount_finder/data/store_sources.dart';
import 'package:discount_finder/domain/product_matcher.dart';
import 'package:http/http.dart' as http;

Future<void> main(List<String> args) async {
  final query = args.join(' ');
  final client = http.Client();
  final r = await PriceSearch(defaultSources(client)).search(query);
  client.close();
  final counts = <String, int>{};
  for (final o in r.offers) {
    counts.update(o.storeId, (n) => n + 1, ifAbsent: () => 1);
  }
  print('У наявності: $counts');
  print('Помилки: ${r.failedStores}');
  for (final g in groupOffers(query, r.offers).take(12)) {
    print('\n${g.title} — магазинів: ${g.storeCount}');
    for (final o in g.offers) {
      print('  ${o.storeId.padRight(9)} ${o.price.round()} ₴  ${o.productTitle}');
    }
  }
}
