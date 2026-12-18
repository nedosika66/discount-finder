import 'catalog.dart';
import 'models.dart';

/// Що є в користувача: підключені програми, баланси балів і знижки.
class Wallet {
  /// Програми, які користувач підключив (id).
  final Set<String> enabledPrograms;

  /// Баланс балів по програмах.
  final Map<String, int> balances;

  /// Усі знижки, доступні користувачу (з каталогу й додані вручну).
  final List<Offer> offers;

  const Wallet({
    required this.enabledPrograms,
    required this.balances,
    required this.offers,
  });
}

/// Рахує найвигідніший спосіб купити товар у кожному магазині.
class Calculator {
  final Map<String, LoyaltyProgram> programs;

  Calculator(Iterable<LoyaltyProgram> programs)
    : programs = {for (final p in programs) p.id: p};

  /// Повертає плани покупки, від найдешевшого до найдорожчого.
  List<PurchasePlan> rank(
    List<PriceOffer> prices,
    Wallet wallet, {
    DateTime? today,
  }) {
    final day = today ?? DateTime.now();
    final plans = [for (final p in prices) bestPlan(p, wallet, day)];
    plans.sort((a, b) {
      final c = a.effectivePrice.compareTo(b.effectivePrice);
      if (c != 0) return c;
      return _totalPoints(a).compareTo(_totalPoints(b));
    });
    return plans;
  }

  /// Найкращий план для однієї ціни в одному магазині.
  PurchasePlan bestPlan(PriceOffer price, Wallet wallet, DateTime day) {
    // Знижки, придатні для цього магазину й товару, згруповані за слотом.
    final bySlot = <Slot, List<Offer>>{for (final s in Slot.values) s: []};
    final kinds = productKindsOf(price.productTitle);
    for (final o in wallet.offers) {
      final program = programs[o.programId];
      if (program == null) continue;
      if (!wallet.enabledPrograms.contains(program.id)) continue;
      if (!o.isValidOn(day)) continue;
      // Знижка в іншому закладі (Сільпо, ОККО…) — не для магазинів пошуку.
      if (o.merchant != null && o.storeIds.isEmpty) continue;
      if (o.storeIds.isNotEmpty && !o.storeIds.contains(price.storeId)) {
        continue;
      }
      if (o.onlyStoreGoods && price.sellerKind == SellerKind.partner) continue;
      if (o.categories.isNotEmpty && !o.categories.contains(price.category)) {
        continue;
      }
      if (o.maxOrder != null && price.price > o.maxOrder!) continue;
      if (!o.appliesToTitle(price.productTitle, kinds)) continue;
      if (o.pointsCost > (wallet.balances[program.id] ?? 0)) continue;
      bySlot[o.slotFor(program.kind)]!.add(o);
    }

    PurchasePlan? best;
    // Перебір: у кожному слоті — нічого або одна зі знижок.
    void search(int slotIndex, List<Offer> chosen) {
      if (slotIndex == Slot.values.length) {
        final plan = _evaluate(price, chosen, wallet);
        if (plan != null && _better(plan, best)) best = plan;
        return;
      }
      final slot = Slot.values[slotIndex];
      search(slotIndex + 1, chosen);
      for (final o in bySlot[slot]!) {
        search(slotIndex + 1, [...chosen, o]);
      }
    }

    search(0, const []);
    return best!;
  }

  bool _better(PurchasePlan a, PurchasePlan? b) {
    if (b == null) return true;
    const eps = 0.005;
    if (a.effectivePrice < b.effectivePrice - eps) return true;
    if (a.effectivePrice > b.effectivePrice + eps) return false;
    // За однакової ціни — менше витрачених балів, потім менше кроків.
    final pa = _totalPoints(a), pb = _totalPoints(b);
    if (pa != pb) return pa < pb;
    return a.steps.length < b.steps.length;
  }

  static int _totalPoints(PurchasePlan p) =>
      p.pointsSpent.values.fold(0, (a, b) => a + b);

  /// Рахує комбінацію знижок. Null, якщо комбінація недопустима.
  PurchasePlan? _evaluate(PriceOffer price, List<Offer> chosen, Wallet wallet) {
    // Перевірка сумісності.
    final slots = {
      for (final o in chosen) o: o.slotFor(programs[o.programId]!.kind),
    };
    for (final o in chosen) {
      for (final other in chosen) {
        if (identical(o, other)) continue;
        if (o.notCombinableWith.contains(slots[other])) return null;
      }
    }

    // Бали однієї програми не можна витратити більше, ніж є.
    final points = <String, int>{};
    for (final o in chosen) {
      if (o.pointsCost == 0) continue;
      points[o.programId] = (points[o.programId] ?? 0) + o.pointsCost;
    }
    for (final e in points.entries) {
      if (e.value > (wallet.balances[e.key] ?? 0)) return null;
    }

    Offer? inSlot(Slot s) {
      for (final o in chosen) {
        if (slots[o] == s) return o;
      }
      return null;
    }

    final steps = <Step>[];
    var toPay = price.price;

    // 1. Промокод.
    final promo = inSlot(Slot.promoCode);
    if (promo != null) {
      if (price.price < promo.minOrder) return null;
      var off = promo.type == BenefitType.percentOff
          ? price.price * promo.value / 100
          : promo.value;
      if (promo.maxBenefit != null && off > promo.maxBenefit!) {
        off = promo.maxBenefit!;
      }
      if (off > toPay) off = toPay;
      if (off <= 0) return null;
      toPay -= off;
      steps.add(Step(promo, off));
    }

    // 2. Оплата частини бонусами магазину.
    final bonus = inSlot(Slot.storeBonus);
    if (bonus != null) {
      if (price.price < bonus.minOrder) return null;
      final balance = (wallet.balances[bonus.programId] ?? 0).toDouble();
      var use = price.price * bonus.maxSharePercent / 100;
      if (use > balance) use = balance;
      if (bonus.maxBenefit != null && use > bonus.maxBenefit!) {
        use = bonus.maxBenefit!;
      }
      if (use > toPay) use = toPay;
      if (use <= 0) return null;
      toPay -= use;
      steps.add(Step(bonus, use));
      points[bonus.programId] = (points[bonus.programId] ?? 0) + use.ceil();
    }

    // 3. Кешбеки рахуються від суми, сплаченої грошима.
    var cashback = 0.0;
    for (final slot in [Slot.referralCashback, Slot.paymentCashback]) {
      final cb = inSlot(slot);
      if (cb == null) continue;
      if (toPay < cb.minOrder) return null;
      var amount = toPay * cb.value / 100;
      if (cb.maxBenefit != null && amount > cb.maxBenefit!) {
        amount = cb.maxBenefit!;
      }
      if (amount <= 0) return null;
      cashback += amount;
      steps.add(Step(cb, amount));
    }

    return PurchasePlan(
      priceOffer: price,
      steps: steps,
      payNow: _round(toPay),
      cashback: _round(cashback),
      pointsSpent: points,
    );
  }

  static double _round(double v) => (v * 100).roundToDouble() / 100;
}
