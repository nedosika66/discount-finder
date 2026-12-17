import 'dart:convert';
import 'dart:io';

import 'package:discount_finder/data/price_search.dart';
import 'package:discount_finder/data/store_sources.dart';
import 'package:discount_finder/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

String fixture(String name) => File('test/fixtures/$name').readAsStringSync();

void main() {
  final client = http.Client();

  // У зразках перший товар у наявності, другий (якщо є) — ні.
  final html = <HtmlSource, (String, double, String)>{
    ComfySource(client): ('iPhone 16 128Gb', 39999, 'https://comfy.ua/ua/'),
    AlloSource(client): ('DualSense', 2799, 'https://allo.ua/ua/'),
    FoxtrotSource(client): ('DualSense', 1499, 'https://www.foxtrot.com.ua/uk/shop/'),
    MoyoSource(client): ('DualSense', 2999, 'https://www.moyo.ua/ua/'),
    EpicentrSource(client): ('iPhone', 0, 'https://epicentrk.ua/ua/shop/'),
    CitrusSource(client): ('DualSense', 2799, 'https://citrus.ua/'),
  };
  for (final e in html.entries) {
    final s = e.key;
    test('${s.storeId}: лише товари в наявності, з ціною й посиланням', () {
      final o = s.parse(fixture('${s.storeId}.html')).single;
      final (title, price, url) = e.value;
      expect(o.storeId, s.storeId);
      expect(o.productTitle, contains(title));
      if (price > 0) expect(o.price, price);
      expect(o.price, greaterThan(0));
      expect(o.url, startsWith(url));
    });

    test('${s.storeId}: порожня видача ≠ незрозуміла сторінка', () {
      expect(
        s.parse('<body>За запитом нічого не знайдено</body>'),
        isEmpty,
      );
      expect(
        () => s.parse('<body>Перевірка<script>"не знайдено"</script></body>'),
        throwsA(isA<StoreException>()),
      );
    });
  }

  test('rozetka: ціни в порядку видачі, без відсутніх товарів', () async {
    final mock = MockClient((r) async {
      final body = r.url.path.endsWith('/catalog/search')
          ? '{"data":{"goods":[{"id":266346021},{"id":223099897}]}}'
          : fixture('rozetka_details.json');
      return http.Response.bytes(utf8.encode(body), 200);
    });
    final o = (await RozetkaSource(mock).search('dualsense')).single;
    expect(o.productTitle, contains('Dualsense White'));
    expect(o.price, 2799);
    expect(o.url, contains('p223099897'));
    expect(o.seller, 'Rozetka');
    expect(o.sellerKind, SellerKind.store);
  });

  test('rozetka: сторонні продавці й RozetkaEU — партнери', () {
    final all = RozetkaSource.parseDetails(fixture('rozetka_details.json'));
    expect(all[400000001]!.seller, 'toGame');
    expect(all[400000001]!.sellerKind, SellerKind.partner);
    expect(all[400000002]!.seller, 'RozetkaEU');
    expect(all[400000002]!.sellerKind, SellerKind.partner);
  });

  test('алло й епіцентр не показують продавця', () async {
    final mock = MockClient((r) async => http.Response.bytes(
        utf8.encode(fixture(
            r.url.host == 'allo.ua' ? 'allo.html' : 'epicentr.html')),
        200));
    for (final s in [AlloSource(mock), EpicentrSource(mock)]) {
      final offers = await s.search('dualsense');
      expect(offers, isNotEmpty);
      expect(offers.map((o) => o.sellerKind).toSet(), {SellerKind.unknown});
    }
    final moyo = await MoyoSource(MockClient((r) async =>
            http.Response.bytes(utf8.encode(fixture('moyo.html')), 200)))
        .search('x');
    expect(moyo.first.sellerKind, SellerKind.store);
  });

  test('запит кодується, помилка одного магазину не ламає інші', () async {
    final asked = <Uri>[];
    final mock = MockClient((r) async {
      asked.add(r.url);
      if (r.url.host == 'allo.ua') return http.Response('', 503);
      return http.Response.bytes(utf8.encode(fixture('moyo.html')), 200);
    });
    final r = await PriceSearch([AlloSource(mock), MoyoSource(mock)])
        .search('чохол & скло');
    expect(asked.map((u) => u.queryParameters['q']).toSet(), {'чохол & скло'});
    expect(r.offers.single.storeId, 'moyo');
    expect(r.failedStores.keys, ['allo']);
  });

  test('comfy: пробіл у запиті — %20, а не +', () {
    expect(ComfySource(client).searchUri('iphone 16 & чохол').query,
        startsWith('q=iphone%2016%20%26%20%D1%87'));
  });

  test('parsePrice', () {
    expect(parsePrice('2\u00a0799 ₴'), 2799);
    expect(parsePrice('1399.00'), 1399);
    expect(parsePrice('1399,50'), 1399.5);
    expect(parsePrice(''), isNull);
    expect(parsePrice('0'), isNull);
    expect(parsePrice(null), isNull);
  });

  test('зміна категорії зберігає решту полів', () {
    const o = PriceOffer(
        storeId: 'ktc', productTitle: 'A', price: 1, category: 'home', url: 'u');
    final c = o.withCategory('food');
    expect((c.storeId, c.productTitle, c.price, c.category, c.url),
        ('ktc', 'A', 1.0, 'food', 'u'));
  });
}
