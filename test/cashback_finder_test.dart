import 'package:discount_finder/domain/cashback_finder.dart';
import 'package:discount_finder/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

StatementItem buy(String description, int mcc, double uah, double cashback,
        {bool hold = false, String? counter}) =>
    StatementItem(
      time: DateTime(2026, 12, 10),
      description: description,
      counterName: counter,
      mcc: mcc,
      amount: -(uah * 100).round(),
      cashbackAmount: (cashback * 100).round(),
      hold: hold,
    );

void main() {
  final now = DateTime(2026, 12, 18);

  test('кешбек у магазинах і категоріях стає знижками до кінця місяця', () {
    final r = findCashback([
      buy('Rozetka', 5399, 1000, 50),
      buy('ROZETKA.UA', 5399, 3000, 149.9),
      buy('Rozetka', 5399, 200, 50), // разова акція — медіана її відкидає
      buy('Сільпо', 5411, 500, 25),
      buy('Цитрус', 5732, 4000, 400, counter: 'ТОВ «ЦИТРУС»'),
      buy('Steam', 5816, 300, 9),
      buy('Повернення', 5411, -500, 0),
      buy('Магазин', 5732, 1000, 0),
      buy('Холд', 5732, 1000, 100, hold: true),
      buy('Невідоме', 1234, 100, 1),
    ], now: now);

    final byId = {for (final s in r.suggestions) s.offer.id: s};
    expect(byId.keys, unorderedEquals([
      'monobank-auto-store-rozetka',
      'monobank-auto-store-citrus',
      'monobank-auto-cat-food',
      'monobank-auto-cat-leisure',
    ]));
    final roz = byId['monobank-auto-store-rozetka']!;
    expect(roz.offer.value, 5);
    expect(roz.offer.storeIds, {'rozetka'});
    expect(roz.offer.categories, isEmpty);
    expect(roz.purchases, 3);
    expect(roz.cashbackTotal, closeTo(249.9, 0.001));
    expect(roz.offer.type, BenefitType.cashbackPercent);
    expect(roz.offer.programId, 'monobank');
    expect(roz.offer.redemption, Redemption.automatic);
    expect(roz.offer.validUntil, DateTime(2026, 12, 31));
    expect(roz.offer.title, 'Кешбек 5% у Rozetka (з виписки monobank)');

    expect(byId['monobank-auto-store-citrus']!.offer.value, 10);
    expect(byId['monobank-auto-cat-leisure']!.offer.value, 3);
    expect(byId['monobank-auto-cat-food']!.offer.categories, {'food'});
    expect(r.suggestions.first.offer.value, 10, reason: 'від більшого');
    expect(r.unmatched, 1);
  });

  test('дробовий відсоток зберігається', () {
    final r = findCashback([buy('Steam', 5816, 1000, 15)], now: now);
    expect(r.suggestions.single.offer.value, 1.5);
    expect(r.suggestions.single.offer.title, startsWith('Кешбек 1.5% —'));
  });

  test('назви магазинів не плутаються зі схожими словами', () {
    expect(storeOf(buy('Gallo bistro', 5812, 1, 0)), isNull);
    expect(storeOf(buy('ALLO', 5732, 1, 0)), 'allo');
    expect(storeOf(buy('Епіцентр К', 5200, 1, 0)), 'epicentr');
  });

  test('без покупок з кешбеком — порожньо', () {
    final r = findCashback([], now: now);
    expect(r.suggestions, isEmpty);
    expect(r.unmatched, 0);
  });
}
