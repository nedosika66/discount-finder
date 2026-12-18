import 'dart:convert';
import 'dart:io';

import 'package:discount_finder/data/app_state.dart';
import 'package:discount_finder/data/itclub_feed.dart';
import 'package:discount_finder/data/offer_catalog.dart';
import 'package:discount_finder/domain/calculator.dart';
import 'package:discount_finder/domain/catalog.dart';
import 'package:discount_finder/domain/models.dart';
import 'package:discount_finder/ui/programs_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

String catalogJson(String updated, {int schema = 1}) => jsonEncode({
  'schema': schema,
  'updated': updated,
  'offers': [
    {
      'id': 'itclub-acc',
      'programId': 'itclub',
      'title': 'IT Club −15% на аксесуари в Алло',
      'type': 'percentOff',
      'value': 15,
      'storeIds': ['allo'],
      'productKinds': ['accessories'],
      'maxOrder': 1000,
      'excludes': ['apple'],
    },
    {
      'id': 'uz-roz',
      'programId': 'uz',
      'title': 'ROZETKA −200 ₴',
      'type': 'fixedOff',
      'value': 200,
      'storeIds': ['rozetka'],
      'pointsCost': 500,
      'checked': '2026-12-01',
    },
  ],
});

void main() {
  test('каталог: id з префіксом, дата перевірки своя або каталогу', () {
    final c = OfferCatalog.parse(catalogJson('2026-12-18'))!;
    expect(c.offers.map((o) => o.id), ['cat:itclub-acc', 'cat:uz-roz']);
    expect(c.offers[0].catalogChecked, DateTime(2026, 12, 18));
    expect(c.offers[1].catalogChecked, DateTime(2026, 12, 1));
    expect(c.offers[0].fromCatalog, isTrue);
    expect(OfferCatalog.parse(catalogJson('2026-12-18', schema: 9)), isNull);
    expect(OfferCatalog.parse('{'), isNull);
  });

  test('вбудований каталог програми розбирається', () {
    final c = OfferCatalog.parse(
      File('catalog/offers.json').readAsStringSync(),
    );
    expect(c, isNotNull);
    expect(c!.offers, isNotEmpty);
    for (final o in c.offers) {
      expect(programById(o.programId), isNotNull, reason: o.id);
      for (final s in o.storeIds) {
        expect(storeById(s), isNotNull, reason: o.id);
      }
    }
  });

  test('умови: аксесуари, ціна до 1000 ₴, винятки за назвою', () {
    final c = OfferCatalog.parse(catalogJson('2026-12-18'))!;
    final calc = Calculator(programs);
    final wallet = Wallet(
      enabledPrograms: {'itclub'},
      balances: const {},
      offers: c.offers,
    );
    PurchasePlan plan(String title, double price) => calc.bestPlan(
      PriceOffer(
        storeId: 'allo',
        productTitle: title,
        price: price,
        category: 'electronics',
      ),
      wallet,
      DateTime(2026, 12, 18),
    );
    expect(plan('Чохол Spigen для Samsung S25', 800).payNow, 680);
    expect(plan('Чохол Spigen для Samsung S25', 1200).steps, isEmpty);
    expect(plan('Навушники Sony WH-1000XM5', 800).steps, isEmpty);
    expect(plan('Чохол Apple MagSafe для iPhone 16', 800).steps, isEmpty);
  });

  test('бали: пропозиція за бали діє лише з достатнім балансом', () {
    final c = OfferCatalog.parse(catalogJson('2026-12-18'))!;
    const price = PriceOffer(
      storeId: 'rozetka',
      productTitle: 'Геймпад',
      price: 2000,
      category: 'electronics',
    );
    final calc = Calculator(programs);
    Wallet w(int balance) => Wallet(
      enabledPrograms: {'uz'},
      balances: {'uz': balance},
      offers: c.offers,
    );
    final day = DateTime(2026, 12, 18);
    expect(calc.bestPlan(price, w(300), day).steps, isEmpty);
    expect(calc.bestPlan(price, w(600), day).payNow, 1800);
  });

  test(
    '«у мене цього немає» прибирає пропозицію з розрахунку й зберігається',
    () async {
      final dir = await Directory.systemTemp.createTemp('wallet');
      final a = AppState();
      await a.load(dir: dir);
      a.setCatalog(OfferCatalog.parse(catalogJson('2026-12-18'))!);
      expect(a.wallet.offers.map((o) => o.id), contains('cat:uz-roz'));
      a.setCatalogOfferAvailable('cat:uz-roz', false);
      expect(a.wallet.offers.map((o) => o.id), isNot(contains('cat:uz-roz')));
      await a.saved;
      final b = AppState();
      await b.load(dir: dir);
      expect(b.hiddenCatalogOffers, {'cat:uz-roz'});
      expect(b.exportJson(), isNot(contains('IT Club −15%')));
      await dir.delete(recursive: true);
    },
  );

  test(
    'оновлення: новіший з GitHub зберігається, старіший ігнорується',
    () async {
      final dir = await Directory.systemTemp.createTemp('catalog');
      var remote = catalogJson('2026-12-20');
      final client = MockClient((r) async {
        expect(
          r.url.toString(),
          'https://raw.githubusercontent.com/o/r/main/catalog/offers.json',
        );
        return http.Response.bytes(utf8.encode(remote), 200);
      });
      final loader = CatalogLoader(client, dir: dir, repo: 'o/r');
      final bundled = catalogJson('2026-12-18');
      final local = await loader.local(bundled);
      expect(local.updated, DateTime(2026, 12, 18));
      final fresh = await loader.refresh(local);
      expect(fresh!.updated, DateTime(2026, 12, 20));
      expect((await loader.local(bundled)).updated, DateTime(2026, 12, 20));
      remote = catalogJson('2026-12-19');
      expect(await loader.refresh(fresh), isNull);
      expect(
        await CatalogLoader(client, dir: dir, repo: '').refresh(local),
        isNull,
      );
      await dir.delete(recursive: true);
    },
  );

  test('IT Club: беремо лише дописи про наші магазини', () {
    final posts = ItClubFeed.parse(
      jsonEncode([
        {
          'modified': '2026-12-11T15:19:24',
          'link': 'https://itclubloyalty.com/ktc/',
          'title': {'rendered': 'Зимові подарунки в КТС &#127873;'},
          'content': {'rendered': '<p>Знижки до &#8211;50% на ktc.ua</p>'},
        },
        {
          'modified': '2026-12-14T17:08:39',
          'link': 'https://itclubloyalty.com/pizza/',
          'title': {'rendered': 'Новинка у MA Pizza'},
          'content': {'rendered': '<p>Смачно</p>'},
        },
      ]),
    );
    expect(posts.single.storeIds, ['ktc']);
    expect(posts.single.text, 'Знижки до –50% на ktc.ua');
  });

  testWidgets('екран програм: галочка «є в мене» біля пропозиції каталогу', (
    tester,
  ) async {
    final state = AppState()
      ..setCatalog(OfferCatalog.parse(catalogJson('2026-12-18'))!)
      ..setProgramEnabled('uz', true);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ProgramsPage(state: state)),
      ),
    );
    final summary = find.text('Пропозиції: враховується 1 з 1');
    await tester.scrollUntilVisible(
      summary,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(summary);
    await tester.pumpAndSettle();
    expect(find.textContaining('ROZETKA −200 ₴'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('catalog-cat:uz-roz')));
    await tester.pumpAndSettle();
    expect(state.hiddenCatalogOffers, {'cat:uz-roz'});
    expect(find.text('Пропозиції: враховується 0 з 1'), findsOneWidget);
  });
}
