import 'package:discount_finder/domain/models.dart';
import 'package:discount_finder/ui/search_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Step;

void main() {
  const promo = Offer(
    id: 'p',
    programId: 'uz',
    title: 'ALLO −300 ₴',
    type: BenefitType.fixedOff,
    value: 300,
    storeIds: {'allo'},
    code: 'ALLO300',
  );

  PurchasePlan plan(SellerKind kind, {String? seller, bool withPromo = true}) =>
      PurchasePlan(
        priceOffer: PriceOffer(
          storeId: 'allo',
          productTitle: 'Геймпад',
          price: 2800,
          category: 'electronics',
          seller: seller,
          sellerKind: kind,
        ),
        steps: [if (withPromo) const Step(promo, 300)],
        payNow: withPromo ? 2500 : 2800,
        cashback: 0,
        pointsSpent: const {},
      );

  Future<void> show(WidgetTester tester, PurchasePlan p) =>
      tester.pumpWidget(MaterialApp(
        home: Scaffold(body: PlanCard(plan: p, place: 1)),
      ));

  testWidgets('продавця не видно — попередження про промокод магазину',
      (tester) async {
    await show(tester, plan(SellerKind.unknown));
    expect(find.textContaining('Перевірте продавця'), findsOneWidget);
    expect(find.textContaining('товару: «ALLO −300 ₴» діє лише'), findsOneWidget);
    expect(find.text('Копіювати'), findsOneWidget);
  });

  testWidgets('сторонній продавець — назва продавця', (tester) async {
    await show(tester, plan(SellerKind.partner, seller: 'toGame',
        withPromo: false));
    expect(find.textContaining('Продавець: toGame'), findsOneWidget);
    expect(find.textContaining('Перевірте продавця'), findsNothing);
  });

  testWidgets('сам магазин — без приміток', (tester) async {
    await show(tester, plan(SellerKind.store));
    expect(find.textContaining('Продавець'), findsNothing);
    expect(find.textContaining('Перевірте продавця'), findsNothing);
  });
}
