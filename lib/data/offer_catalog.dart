import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../domain/models.dart';
import 'updates.dart';

/// Спільний каталог пропозицій програм лояльності (`catalog/offers.json`
/// у публічному репозиторії). Користувач лише вмикає свої програми,
/// а програма знає всі їхні знижки з умовами.
class OfferCatalog {
  /// Найновіша версія формату, яку розуміє ця програма.
  static const schema = 1;

  final DateTime updated;
  final List<Offer> offers;

  const OfferCatalog({required this.updated, required this.offers});

  static final empty = OfferCatalog(updated: DateTime(2000), offers: const []);

  /// Розбирає файл каталогу. Кожна пропозиція позначається датою
  /// перевірки (своєю або всього каталогу). Null — файл зіпсований
  /// або новішого формату.
  static OfferCatalog? parse(String text) {
    try {
      final j = jsonDecode(text) as Map<String, dynamic>;
      if ((j['schema'] as num? ?? 1) > schema) return null;
      final updated = DateTime.parse(j['updated'] as String);
      return OfferCatalog(
        updated: updated,
        offers: [
          for (final raw in j['offers'] as List)
            _offer(raw as Map<String, dynamic>, updated),
        ],
      );
    } catch (_) {
      return null;
    }
  }

  static Offer _offer(Map<String, dynamic> j, DateTime updated) =>
      Offer.fromJson({
        'checked': updated.toIso8601String().substring(0, 10),
        ...j,
        'id': 'cat:${j['id']}',
      });
}

/// Звідки береться каталог: вбудований у програму, збережена копія
/// й свіжий файл з GitHub. Перемагає найновіший за `updated`.
class CatalogLoader {
  final http.Client client;
  final Directory dir;
  final String repo;

  CatalogLoader(this.client, {required this.dir, String? repo})
    : repo = repo ?? releasesRepo;

  File get _cache => File('${dir.path}/catalog.json');

  Uri get url => Uri.parse(
    'https://raw.githubusercontent.com/$repo/main/catalog/offers.json',
  );

  /// Найновіший з вбудованого й збереженого.
  Future<OfferCatalog> local(String bundled) async {
    var best = OfferCatalog.parse(bundled) ?? OfferCatalog.empty;
    try {
      if (await _cache.exists()) {
        final cached = OfferCatalog.parse(await _cache.readAsString());
        if (cached != null && cached.updated.isAfter(best.updated)) {
          best = cached;
        }
      }
    } on FileSystemException {
      // Немає доступу до копії — лишається вбудований.
    }
    return best;
  }

  /// Свіжий каталог з GitHub, якщо він новіший за [current]. Без мережі
  /// чи з помилкою — null, програма працює зі своїм.
  Future<OfferCatalog?> refresh(OfferCatalog current) async {
    if (repo.isEmpty) return null;
    try {
      final r = await client
          .get(url, headers: {'User-Agent': 'DiscountFinder/$appVersion'})
          .timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) return null;
      final text = utf8.decode(r.bodyBytes);
      final fresh = OfferCatalog.parse(text);
      if (fresh == null || !fresh.updated.isAfter(current.updated)) return null;
      await dir.create(recursive: true);
      await _cache.writeAsString(text, flush: true);
      return fresh;
    } catch (_) {
      return null;
    }
  }
}
