import 'dart:convert';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;
import 'package:http/http.dart' as http;

import '../domain/models.dart';
import 'price_search.dart';

/// Магазини, для яких працює автоматичний пошук.
///
/// KTC тут немає: його пошук віддає товари лише разом із захисним токеном
/// сайту, а обходити захист від ботів не будемо. Ціна KTC вводиться вручну.
List<PriceSource> defaultSources([http.Client? client]) {
  final c = client ?? http.Client();
  return [
    RozetkaSource(c),
    ComfySource(c),
    AlloSource(c),
    FoxtrotSource(c),
    MoyoSource(c),
    EpicentrSource(c),
    CitrusSource(c),
  ];
}

/// Магазин відповів помилкою або сторінкою, яку не вдалося розібрати.
class StoreException implements Exception {
  final String message;

  const StoreException(this.message);

  @override
  String toString() => message;
}

Future<String> _get(http.Client client, Uri uri) async {
  final r = await client.get(uri, headers: const {
    'User-Agent': 'DiscountFinder/1.0',
    'Accept-Language': 'uk-UA,uk;q=0.9',
  });
  if (r.statusCode != 200) throw StoreException('HTTP ${r.statusCode}');
  return utf8.decode(r.bodyBytes, allowMalformed: true);
}

/// Магазин, у якого товари є прямо в HTML сторінки пошуку.
abstract class HtmlSource implements PriceSource {
  final http.Client client;

  const HtmlSource(this.client);

  Uri searchUri(String query);

  /// Базова адреса для відносних посилань.
  Uri get base;

  /// Селектор картки товару.
  String get cardSelector;

  /// Товар з картки. Null — немає в наявності або немає ціни.
  PriceOffer? parseCard(Element card);

  @override
  Future<List<PriceOffer>> search(String query) async =>
      parse(await _get(client, searchUri(query)));

  List<PriceOffer> parse(String body) {
    final page = html.parse(body);
    final cards = page.querySelectorAll(cardSelector);
    // Немає ні карток, ні повідомлення «не знайдено» — сайт змінив верстку
    // або показав сторінку захисту. Це помилка, а не порожній результат.
    if (cards.isEmpty && !_saysNotFound(page)) {
      throw const StoreException('Не вдалося розпізнати сторінку магазину');
    }
    return [for (final c in cards) ?parseCard(c)];
  }

  static bool _saysNotFound(Document page) {
    // У скриптах є тексти на всі випадки — дивимося лише на видимий.
    for (final e in page.querySelectorAll('script, style, template')) {
      e.remove();
    }
    return RegExp('не знайдено|немає результатів', caseSensitive: false)
        .hasMatch(page.body?.text ?? '');
  }

  /// Хто продає товари в цьому магазині. Маркетплейси, що не показують
  /// продавця у видачі, — [SellerKind.unknown].
  SellerKind get sellerKind => SellerKind.store;

  PriceOffer? offer(String? title, String? price, String? href) {
    final t = title?.replaceAll(RegExp(r'\s+'), ' ').trim() ?? '';
    final p = parsePrice(price);
    if (t.isEmpty || p == null || href == null || href.isEmpty) return null;
    return PriceOffer(
      storeId: storeId,
      productTitle: t,
      price: p,
      category: 'electronics',
      url: base.resolve(href).toString(),
      sellerKind: sellerKind,
    );
  }
}

/// «2 799 ₴», «1399.00» → число. Null, якщо ціни немає.
double? parsePrice(String? text) {
  if (text == null) return null;
  final s = text.replaceAll(RegExp(r'[^\d.,]'), '').replaceAll(',', '.');
  final p = double.tryParse(s);
  return p == null || p <= 0 ? null : p;
}

/// Rozetka: відкритий JSON, яким користується сам сайт. Спершу пошук дає id,
/// потім окремим запитом — назви й ціни.
class RozetkaSource implements PriceSource {
  static const _maxDetails = 60;
  final http.Client client;

  const RozetkaSource(this.client);

  @override
  String get storeId => 'rozetka';

  Uri _uri(String path, Map<String, String> query) =>
      Uri.https('common-api.rozetka.com.ua', '/v1/api/$path', {
        'country': 'UA',
        'lang': 'ua',
        'platform': 'desktop',
        ...query,
      });

  @override
  Future<List<PriceOffer>> search(String query) async {
    // redirected=1 — щоб замість переходу в категорію прийшов список товарів.
    final ids = parseIds(await _get(client,
        _uri('catalog/search', {'page': '1', 'text': query, 'redirected': '1'})));
    if (ids.isEmpty) return const [];
    final offers = parseDetails(await _get(client,
        _uri('product/details', {'ids': ids.take(_maxDetails).join(',')})));
    // Деталі приходять у довільному порядку — повертаємо порядок пошуку.
    return [for (final id in ids) ?offers[id]];
  }

  /// id продавця «Rozetka» — сама Rozetka. Решта, зокрема RozetkaEU
  /// (товари з Польщі, на які не діють сертифікати й промокоди), — партнери.
  static const _rozetkaSeller = 5;

  static String? _seller(Map<String, dynamic> g) =>
      (g['seller'] as Map?)?['title'] as String?;

  static SellerKind _sellerKind(Map<String, dynamic> g) {
    final id = g['seller_id'] ?? (g['seller'] as Map?)?['id'];
    if (id is! num) return SellerKind.unknown;
    return id == _rozetkaSeller ? SellerKind.store : SellerKind.partner;
  }

  static List<int> parseIds(String body) {
    final data = (jsonDecode(body) as Map)['data'];
    if (data is! Map || data['goods'] is! List) {
      throw const StoreException('Неочікувана відповідь пошуку');
    }
    return [for (final g in data['goods'] as List) (g as Map)['id'] as int];
  }

  static Map<int, PriceOffer> parseDetails(String body) {
    final data = (jsonDecode(body) as Map)['data'];
    if (data is! List) {
      throw const StoreException('Неочікувана відповідь з цінами');
    }
    const inStock = {'available', 'limited'};
    return {
      for (final g in data.cast<Map<String, dynamic>>())
        if (inStock.contains(g['sell_status']) &&
            g['price'] is num &&
            (g['price'] as num) > 0)
          g['id'] as int: PriceOffer(
            storeId: 'rozetka',
            productTitle: (g['title'] as String).trim(),
            price: (g['price'] as num).toDouble(),
            category: 'electronics',
            url: g['href'] as String?,
            seller: _seller(g),
            sellerKind: _sellerKind(g),
          ),
    };
  }
}

class ComfySource extends HtmlSource {
  const ComfySource(super.client);

  @override
  String get storeId => 'comfy';

  @override
  Uri get base => Uri.parse('https://comfy.ua');

  @override
  Uri searchUri(String query) => base.replace(
      path: '/ua/search/',
      // Пробіл лише як %20: запит із «+» сайт перенаправляє або відхиляє (403).
      query: 'q=${Uri.encodeComponent(query)}');

  @override
  String get cardSelector => '.product-tile-catalog';

  @override
  PriceOffer? parseCard(Element card) {
    final raw = card.querySelector('[data-ssi-info]')?.attributes['data-ssi-info'];
    if (raw == null) return null;
    final info = jsonDecode(raw) as Map<String, dynamic>;
    final price = info['price'] as Map<String, dynamic>;
    final stock = info['remainsFlag'] as Map<String, dynamic>;
    if (stock['isAvailable'] != true || stock['isPreorder'] == true) return null;
    final special = price['specialPrice'] as num? ?? 0;
    final link = card.querySelector('a.product-tile-title__name');
    return offer(
      link?.querySelector('span[title]')?.attributes['title'],
      '${special > 0 ? special : price['price']}',
      link?.attributes['href'],
    );
  }
}

class AlloSource extends HtmlSource {
  const AlloSource(super.client);

  @override
  SellerKind get sellerKind => SellerKind.unknown;

  @override
  String get storeId => 'allo';

  @override
  Uri get base => Uri.parse('https://allo.ua');

  @override
  Uri searchUri(String query) => base.replace(
      path: '/ua/catalogsearch/result/', queryParameters: {'q': query});

  @override
  String get cardSelector => '.products-layout__item';

  @override
  PriceOffer? parseCard(Element card) {
    if (card.querySelector('button.v-btn--cart') == null) return null;
    final link = card.querySelector('a.product-card__title');
    return offer(link?.text, card.querySelector('.v-pb__cur .sum')?.text,
        link?.attributes['href']);
  }
}

class FoxtrotSource extends HtmlSource {
  const FoxtrotSource(super.client);

  @override
  String get storeId => 'foxtrot';

  @override
  Uri get base => Uri.parse('https://www.foxtrot.com.ua');

  @override
  Uri searchUri(String query) =>
      base.replace(path: '/uk/search', queryParameters: {'query': query});

  @override
  String get cardSelector => '.product-card[data-title]';

  @override
  PriceOffer? parseCard(Element card) {
    if (card.querySelector('button[data-button-type="buy"]') == null) return null;
    return offer(card.attributes['data-title'], card.attributes['data-price'],
        card.querySelector('a[data-ecom]')?.attributes['href']);
  }
}

class MoyoSource extends HtmlSource {
  const MoyoSource(super.client);

  @override
  String get storeId => 'moyo';

  @override
  Uri get base => Uri.parse('https://www.moyo.ua');

  @override
  Uri searchUri(String query) =>
      base.replace(path: '/ua/search/new/', queryParameters: {'q': query});

  @override
  String get cardSelector => '.product-card[data-name]';

  @override
  PriceOffer? parseCard(Element card) {
    if (card.attributes['data-available'] != 'true') return null;
    return offer(card.attributes['data-name'], card.attributes['data-price'],
        card.querySelector('a.product-card_title')?.attributes['href']);
  }
}

/// Класи в Епіцентру випадкові, тож спираємося на data-атрибути й розмітку
/// schema.org.
class EpicentrSource extends HtmlSource {
  @override
  SellerKind get sellerKind => SellerKind.unknown;

  const EpicentrSource(super.client);

  @override
  String get storeId => 'epicentr';

  @override
  Uri get base => Uri.parse('https://epicentrk.ua');

  @override
  Uri searchUri(String query) =>
      base.replace(path: '/ua/search/', queryParameters: {'q': query});

  @override
  String get cardSelector => '[data-test-small-card]';

  @override
  PriceOffer? parseCard(Element card) {
    final stock = card
        .querySelector('[itemprop="availability"]')
        ?.attributes['content'];
    if (stock == null || !stock.endsWith('/InStock')) return null;
    final link = card.querySelector('[data-product-card-name] a');
    return offer(
      link?.attributes['title'],
      card
          .querySelector('[data-product-price-main] data[itemprop="price"]')
          ?.attributes['value'],
      link?.attributes['href'],
    );
  }
}

class CitrusSource extends HtmlSource {
  const CitrusSource(super.client);

  @override
  String get storeId => 'citrus';

  // www.ctrs.com.ua перенаправляє сюди.
  @override
  Uri get base => Uri.parse('https://citrus.ua');

  @override
  Uri searchUri(String query) =>
      base.replace(path: '/search/', queryParameters: {'query': query});

  @override
  String get cardSelector => 'a[class*="MainProductCard-module__link"]';

  @override
  PriceOffer? parseCard(Element card) {
    if (card.querySelector('button[class*="add-basket"]') == null) return null;
    return offer(
      card.attributes['title'],
      card.querySelector('[data-price]')?.attributes['data-price'],
      card.attributes['href'],
    );
  }
}
