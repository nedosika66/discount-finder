import 'package:discount_finder/data/app_state.dart';
import 'package:discount_finder/data/price_search.dart';
import 'package:discount_finder/domain/models.dart';
import 'package:discount_finder/ui/search_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class FakeSource implements PriceSource {
  @override
  final String storeId;
  final Map<String, double>? goods;

  const FakeSource(this.storeId, this.goods);

  @override
  Future<List<PriceOffer>> search(String query) async => [
        for (final e in (goods ?? (throw Exception('503'))).entries)
          PriceOffer(
            storeId: storeId,
            productTitle: e.key,
            price: e.value,
            category: 'electronics',
          ),
      ];
}

void main() {
  testWidgets('пошук → вибір товару → рейтинг магазинів зі знижками',
      (tester) async {
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final state = AppState()
      ..setProgramEnabled('itclub', true)
      ..upsertOffer(const Offer(
        id: 'it',
        programId: 'itclub',
        title: 'IT Club −10%',
        type: BenefitType.percentOff,
        value: 10,
        storeIds: {'ktc', 'moyo'},
      ));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SearchPage(state: state, sources: const [
          FakeSource('rozetka', {
            'Геймпад Sony DualSense White': 2800,
            'Геймпад Sony DualSense Edge': 8000,
          }),
          FakeSource('moyo', {
            'Геймпад DualSense для PS5 Black': 3000,
            'Геймпад DualSense для PS5 Red': 2900,
          }),
          FakeSource('allo', null),
        ]),
      ),
    ));
    await tester.enterText(find.byType(TextField).first, 'dualsense');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    expect(find.text('Не вдалося отримати ціни: Алло'), findsOneWidget);
    expect(find.text('Rozetka, MOYO'), findsOneWidget);
    expect(find.byType(PlanCard), findsNothing);

    await tester.tap(find.text('Rozetka, MOYO'));
    await tester.pumpAndSettle();

    // Один план на магазин: у MOYO — дешевший колір, і зі знижкою він перший.
    var cards = tester.widgetList<PlanCard>(find.byType(PlanCard)).toList();
    expect(cards.map((c) => c.plan.priceOffer.storeId), ['moyo', 'rozetka']);
    expect(cards.first.plan.effectivePrice, 2610);

    // KTC автоматично не шукається — ціну можна додати вручну.
    await tester.tap(find.text('Ввести ціни вручну'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'KTC'), '2500');
    await tester.pumpAndSettle();
    cards = tester.widgetList<PlanCard>(find.byType(PlanCard)).toList();
    expect(cards.map((c) => c.plan.priceOffer.storeId),
        ['ktc', 'moyo', 'rozetka']);

    await tester.tap(find.text('До списку товарів'));
    await tester.pumpAndSettle();
    expect(find.byType(PlanCard), findsNothing);
    expect(find.text('Оберіть товар'), findsOneWidget);
  });
}
