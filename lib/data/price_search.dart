import '../domain/models.dart';

/// Джерело цін одного магазину. Кожен магазин отримає свою реалізацію,
/// що шукає товар на його сайті.
abstract class PriceSource {
  String get storeId;

  Future<List<PriceOffer>> search(String query);
}

/// Шукає товар в усіх підключених магазинах паралельно.
/// Помилка одного магазину не ламає пошук в інших.
class PriceSearch {
  final List<PriceSource> sources;

  const PriceSearch(this.sources);

  Future<SearchResult> search(String query) async {
    final failed = <String, Object>{};
    final results = await Future.wait(sources.map((s) async {
      try {
        return await s.search(query).timeout(const Duration(seconds: 15));
      } catch (e) {
        failed[s.storeId] = e;
        return <PriceOffer>[];
      }
    }));
    return SearchResult(
      offers: results.expand((r) => r).toList(),
      failedStores: failed,
    );
  }
}

class SearchResult {
  final List<PriceOffer> offers;
  final Map<String, Object> failedStores;

  const SearchResult({required this.offers, required this.failedStores});
}
