import 'package:discount_finder/data/app_state.dart';
import 'package:discount_finder/data/offer_catalog.dart';
import 'package:discount_finder/domain/calculator.dart';
import 'package:discount_finder/domain/catalog.dart';
import 'package:discount_finder/domain/models.dart';
import 'package:discount_finder/ui/deals_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final silpo = Offer(
  id: 'cat:uz-silpo',
  programId: 'uz',
  title: 'Знижка 10% при онлайн-замовленні від 1000 грн',
  type: BenefitType.percentOff,
  value: 10,
  minOrder: 1000,
  pointsCost: 1000,
  merchant: 'Сільпо',
  group: 'Продукти та супермаркети',
  catalogChecked: DateTime(2026, 12, 18),
);
final okko = Offer(
  id: 'cat:uz-okko',
  programId: 'uz',
  title: 'Додатковий паливний Fishback',
  type: BenefitType.percentOff,
  value: 0,
  pointsCost: 5000,
  merchant: 'ОККО',
  group: 'Транспорт',
  catalogChecked: DateTime(2026, 12, 18),
);

void main() {
  AppState stateWith() => AppState()
    ..setCatalog(
      OfferCatalog(updated: DateTime(2026, 12, 18), offers: [silpo, okko]),
    )
    ..setProgramEnabled('uz', true)
    ..setBalance('uz', 3989);

  Future<void> pump(WidgetTester tester, AppState state) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: DealsPage(state: state, now: () => DateTime(2026, 12, 18)),
      ),
    ));
  }

  testWidgets('пошук за закладом і перевірка балів', (tester) async {
    final state = stateWith();
    await pump(tester, state);
    expect(find.textContaining('Сільпо —'), findsOneWidget);
    expect(find.textContaining('ОККО —'), findsOneWidget);
    expect(find.text('Бракує 1011 бали УЗ'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('deals-search')), 'сільпо');
    await tester.pump();
    expect(find.textContaining('Сільпо —'), findsOneWidget);
    expect(find.textContaining('ОККО —'), findsNothing);

    await tester.enterText(find.byKey(const ValueKey('deals-search')), '');
    await tester.tap(find.text('Лише ті, на які вистачає балів'));
    await tester.pump();
    expect(find.textContaining('ОККО —'), findsNothing);
  });

  testWidgets('вимкнена програма — її пропозицій немає', (tester) async {
    final state = stateWith()..setProgramEnabled('uz', false);
    await pump(tester, state);
    expect(find.textContaining('Сільпо —'), findsNothing);
  });

  test('знижка в іншому закладі не потрапляє в розрахунок магазину', () {
    final calc = Calculator(programs);
    final plan = calc.bestPlan(
      const PriceOffer(
        storeId: 'rozetka',
        productTitle: 'Кава',
        price: 2000,
        category: 'food',
      ),
      Wallet(
        enabledPrograms: {'uz'},
        balances: const {'uz': 5000},
        offers: [silpo],
      ),
      DateTime(2026, 12, 18),
    );
    expect(plan.steps, isEmpty);
  });
}
