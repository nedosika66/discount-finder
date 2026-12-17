import 'package:discount_finder/domain/calculator.dart';
import 'package:discount_finder/domain/catalog.dart';
import 'package:discount_finder/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final calc = Calculator(programs);
  final today = DateTime(2026, 12, 16);

  const gamepadKtc = PriceOffer(
    storeId: 'ktc',
    productTitle: 'Геймпад',
    price: 1500,
    category: 'electronics',
  );
  const gamepadRozetka = PriceOffer(
    storeId: 'rozetka',
    productTitle: 'Геймпад',
    price: 1400,
    category: 'electronics',
  );

  const itClubKtc = Offer(
    id: 'it-ktc',
    programId: 'itclub',
    title: 'IT Club −10% у KTC',
    type: BenefitType.percentOff,
    value: 10,
    storeIds: {'ktc'},
  );
  const mono = Offer(
    id: 'mono-el',
    programId: 'monobank',
    title: 'Кешбек 10% на електроніку',
    type: BenefitType.cashbackPercent,
    value: 10,
    categories: {'electronics'},
    redemption: Redemption.automatic,
  );

  test('промокод + кешбек: приклад із геймпадом у KTC', () {
    final wallet = Wallet(
      enabledPrograms: {'itclub', 'monobank'},
      balances: const {},
      offers: const [itClubKtc, mono],
    );
    final plan = calc.bestPlan(gamepadKtc, wallet, today);
    expect(plan.payNow, 1350);
    expect(plan.cashback, 135);
    expect(plan.effectivePrice, 1215);
    expect(plan.steps.map((s) => s.offer.id), ['it-ktc', 'mono-el']);
  });

  test('промокод магазину не діє на товар стороннього продавця', () {
    const promo = Offer(
      id: 'roz-200',
      programId: 'uz',
      title: 'ROZETKA −200 ₴',
      type: BenefitType.fixedOff,
      value: 200,
      storeIds: {'rozetka'},
    );
    final wallet = Wallet(
      enabledPrograms: {'uz', 'monobank'},
      balances: const {},
      offers: [promo, mono],
    );
    PriceOffer sold(SellerKind kind) => PriceOffer(
          storeId: 'rozetka',
          productTitle: 'Геймпад',
          price: 1400,
          category: 'electronics',
          sellerKind: kind,
        );
    // Сам магазин: промокод і кешбек.
    expect(calc.bestPlan(sold(SellerKind.store), wallet, today).payNow, 1200);
    // Сторонній продавець: лише кешбек картки.
    final partner = calc.bestPlan(sold(SellerKind.partner), wallet, today);
    expect(partner.payNow, 1400);
    expect(partner.steps.map((s) => s.offer.id), ['mono-el']);
    // Продавця не видно: рахуємо, але інтерфейс попереджає.
    expect(calc.bestPlan(sold(SellerKind.unknown), wallet, today).payNow, 1200);
    // Якщо власник позначив, що промокод діє на всіх продавців.
    final anySeller = Wallet(
      enabledPrograms: {'uz'},
      balances: const {},
      offers: [
        Offer.fromJson({...promo.toJson(), 'storeGoodsOnly': false}),
      ],
    );
    expect(
        calc.bestPlan(sold(SellerKind.partner), anySeller, today).payNow, 1200);
  });

  test('вимкнена програма не враховується', () {
    final wallet = Wallet(
      enabledPrograms: {'monobank'},
      balances: const {},
      offers: const [itClubKtc, mono],
    );
    expect(calc.bestPlan(gamepadKtc, wallet, today).payNow, 1500);
  });

  test('обмін балів УЗ на промокод Rozetka, якщо балів вистачає', () {
    const uzRozetka = Offer(
      id: 'uz-roz-200',
      programId: 'uz',
      title: 'ROZETKA −200 ₴',
      type: BenefitType.fixedOff,
      value: 200,
      storeIds: {'rozetka'},
      minOrder: 1000,
      pointsCost: 500,
    );
    final rich = Wallet(
      enabledPrograms: {'uz'},
      balances: const {'uz': 600},
      offers: const [uzRozetka],
    );
    final plan = calc.bestPlan(gamepadRozetka, rich, today);
    expect(plan.payNow, 1200);
    expect(plan.pointsSpent, {'uz': 500});

    final poor = Wallet(
      enabledPrograms: {'uz'},
      balances: const {'uz': 100},
      offers: const [uzRozetka],
    );
    expect(calc.bestPlan(gamepadRozetka, poor, today).payNow, 1400);
  });

  test('вибирається кращий із двох промокодів, а не обидва', () {
    const small = Offer(
      id: 'a',
      programId: 'itclub',
      title: '−5%',
      type: BenefitType.percentOff,
      value: 5,
    );
    const big = Offer(
      id: 'b',
      programId: 'itclub',
      title: '−100 ₴',
      type: BenefitType.fixedOff,
      value: 100,
    );
    final wallet = Wallet(
      enabledPrograms: {'itclub'},
      balances: const {},
      offers: const [small, big],
    );
    final plan = calc.bestPlan(gamepadKtc, wallet, today);
    expect(plan.steps.single.offer.id, 'b');
  });

  test('мінімальна сума, термін дії й ліміт знижки', () {
    final expired = Offer(
      id: 'old',
      programId: 'itclub',
      title: 'старий',
      type: BenefitType.fixedOff,
      value: 500,
      validUntil: DateTime(2026, 12, 1),
    );
    const minOrder = Offer(
      id: 'min',
      programId: 'itclub',
      title: 'від 2000',
      type: BenefitType.fixedOff,
      value: 300,
      minOrder: 2000,
    );
    const capped = Offer(
      id: 'cap',
      programId: 'itclub',
      title: '−50%, макс 200',
      type: BenefitType.percentOff,
      value: 50,
      maxBenefit: 200,
    );
    final wallet = Wallet(
      enabledPrograms: {'itclub'},
      balances: const {},
      offers: [expired, minOrder, capped],
    );
    final plan = calc.bestPlan(gamepadKtc, wallet, today);
    expect(plan.steps.single.offer.id, 'cap');
    expect(plan.payNow, 1300);
  });

  test('бонуси магазину: частка ціни й баланс', () {
    const rozBonus = Offer(
      id: 'rb',
      programId: 'rozetka_club',
      title: 'Оплата бонусами',
      type: BenefitType.bonusPayment,
      value: 0,
      storeIds: {'rozetka'},
      maxSharePercent: 30,
      redemption: Redemption.automatic,
    );
    final wallet = Wallet(
      enabledPrograms: {'rozetka_club'},
      balances: const {'rozetka_club': 1000},
      offers: const [rozBonus],
    );
    final plan = calc.bestPlan(gamepadRozetka, wallet, today);
    expect(plan.payNow, 980); // 30% від 1400 = 420
    expect(plan.pointsSpent, {'rozetka_club': 420});
  });

  test('несумісні знижки не поєднуються', () {
    const promoNoCashback = Offer(
      id: 'p',
      programId: 'itclub',
      title: '−10%, без кешбек-сервісів',
      type: BenefitType.percentOff,
      value: 10,
      notCombinableWith: {Slot.referralCashback},
    );
    const lety = Offer(
      id: 'l',
      programId: 'letyshops',
      title: 'LetyShops 15%',
      type: BenefitType.cashbackPercent,
      value: 15,
      redemption: Redemption.link,
    );
    final wallet = Wallet(
      enabledPrograms: {'itclub', 'letyshops'},
      balances: const {},
      offers: const [promoNoCashback, lety],
    );
    final plan = calc.bestPlan(gamepadKtc, wallet, today);
    // 1500 − 15% = 1275 краще, ніж 1350 з промокодом.
    expect(plan.steps.single.offer.id, 'l');
    expect(plan.effectivePrice, 1275);
  });

  test('рейтинг магазинів', () {
    final wallet = Wallet(
      enabledPrograms: {'itclub', 'monobank'},
      balances: const {},
      offers: const [itClubKtc, mono],
    );
    final ranked = calc.rank([gamepadRozetka, gamepadKtc], wallet, today: today);
    expect(ranked.map((p) => p.priceOffer.storeId), ['ktc', 'rozetka']);
    expect(ranked[1].effectivePrice, 1260);
  });
}
