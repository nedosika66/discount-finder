import 'package:discount_finder/domain/catalog.dart';
import 'package:discount_finder/domain/models.dart';
import 'package:discount_finder/domain/offer_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 18);

  // Справжній результат розпізнавання Windows (російською та англійською)
  // зображення з текстом:
  //   Знижка 15% на техніку у Фокстрот
  //   Промокод: FOXTROT2026
  //   Мінімальна сума замовлення від 3 000 грн
  //   Діє до 31.12.2026. Знижка не більше 1500 ₴
  //   Кешбек 7% в Епіцентрі · 200 грн на Цитрус
  const ru = 'Знижка 15% на TexHikY у Фокстрот\n'
      'Промокод: FOXTROT2026\n'
      'сума замовлення 3 000 грн\n'
      'де до 31.12.2026. знижка не 1500 а\n'
      'Кешбек 7% в • 200 грн на Цитрус';
  const en = '3HVIXKa 15% Ha TeXHiKY y @OKCTPOT\n'
      'npoM0K0A: FOXTROT2026\n'
      'MiHiMaJ1bHa CYMa 3aMOBneHHfi Bia 3 000 rpH\n'
      'Ai€ 31.12.2026. He 6iJlbUje 1500\n'
      'Kew6el< 7% B EniueHTpi • 200 rpH Ha UL,1Tpyc';

  test('розпізнаний скріншот: що вдалося прочитати', () {
    final d = parseOfferText([ru, en], now: now);
    expect(d.code, 'FOXTROT2026');
    expect(d.minOrder, 3000);
    expect(d.validUntil, DateTime(2026, 12, 31));
    expect(d.value, 15);
    expect(d.title, 'Знижка 15% на TexHikY у Фокстрот');
    // Магазини знаходяться і в зіпсованому англійському варіанті.
    expect(d.storeIds, containsAll(['foxtrot', 'citrus', 'epicentr']));
    // У тексті є «Кешбек», тож відсоток вважаємо кешбеком.
    expect(d.type, BenefitType.cashbackPercent);
  });

  test('проста знижка у відсотках з максимумом', () {
    final d = parseOfferText([
      'Rozetka\n-10% на смартфони\nне більше 500 грн\nдо 15 січня',
    ], now: now);
    expect(d.type, BenefitType.percentOff);
    expect(d.value, 10);
    expect(d.maxBenefit, 500);
    expect(d.storeIds, {'rozetka'});
    expect(d.categories, {'electronics'});
    expect(d.validUntil, DateTime(2027, 1, 15), reason: 'січень наступного року');
    expect(d.code, isNull);
  });

  test('фіксована сума за бали Укрзалізниці', () {
    final d = parseOfferText([
      'Залізні друзі\n200 ₴ знижки в Comfy\nза 1500 обіймашок\n'
          'при замовленні від 2 000 ₴\nкод COMFY-UZ200 діє до 28.02.2027',
    ], now: now);
    expect(d.programId, 'uz');
    expect(d.type, BenefitType.fixedOff);
    expect(d.value, 200);
    expect(d.maxBenefit, isNull);
    expect(d.minOrder, 2000);
    expect(d.pointsCost, 1500);
    expect(d.storeIds, {'comfy'});
    expect(d.code, 'COMFY-UZ200');
    expect(d.validUntil, DateTime(2027, 2, 28));
  });

  test('ціна з копійками не вважається датою', () {
    final d = parseOfferText(['Кешбек 1.5% у MOYO, 2.5 грн бонус'], now: now);
    expect(d.validUntil, isNull);
    expect(d.value, 1.5);
    expect(d.storeIds, {'moyo'});
  });

  test('чернетка стає знижкою з потрібною програмою', () {
    final draft = parseOfferText(['Кешбек 3% у Алло'], now: now);
    final o = draft.toOffer(id: 'x', fallbackProgram: 'monobank');
    expect(o.programId, 'monobank');
    expect(o.type, BenefitType.cashbackPercent);
    expect(o.redemption, Redemption.automatic);
    expect(o.storeIds, {'allo'});

    final bonus = const OfferDraft(title: 'Бонуси').toOffer(
        id: 'y', fallbackProgram: 'rozetka_club');
    expect(bonus.storeIds, {'rozetka'});
  });

  test('порожній або чужий текст — нічого не знайдено', () {
    expect(parseOfferText([], now: now).found, 0);
    expect(parseOfferText(['Привіт, як справи?'], now: now).found, 0);
  });

  test('назви магазинів у тексті', () {
    expect(storesInText('Gallo bistro'), isEmpty);
    expect(storesInText('АЛЛО та Розетка'), ['rozetka', 'allo']);
  });
}
