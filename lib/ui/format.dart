import 'package:intl/intl.dart';

import '../domain/catalog.dart';
import '../domain/models.dart';

final _money = NumberFormat.decimalPatternDigits(
  locale: 'uk',
  decimalDigits: 0,
);
final _date = DateFormat('dd.MM.yyyy');

String uah(double v) => '${_money.format(v.round())} ₴';

String date(DateTime d) => _date.format(d);

String benefitText(Offer o) {
  switch (o.type) {
    case BenefitType.percentOff:
      return '−${_num(o.value)}%';
    case BenefitType.fixedOff:
      return '−${uah(o.value)}';
    case BenefitType.cashbackPercent:
      return 'кешбек ${_num(o.value)}%';
    case BenefitType.bonusPayment:
      return 'оплата бонусами до ${_num(o.maxSharePercent)}%';
  }
}

/// Умови знижки одним рядком: де, на що, від/до якої суми, скільки балів.
String conditionsText(Offer o) {
  final parts = <String>[
    if (o.merchant != null && o.storeIds.isEmpty)
      o.merchant!
    else
      o.storeIds.isEmpty
          ? 'усі магазини'
          : o.storeIds.map((s) => storeById(s)?.name ?? s).join(', '),
    if (o.city != null) o.city!,
    if (o.categories.isNotEmpty)
      o.categories.map((c) => categories[c] ?? c).join(', '),
    if (o.productKinds.isNotEmpty)
      'лише ${o.productKinds.map((k) => (productKindNames[k] ?? k).toLowerCase()).join(', ')}',
    if (o.minOrder > 0) 'від ${uah(o.minOrder)}',
    if (o.maxOrder != null) 'товари до ${uah(o.maxOrder!)}',
    if (o.maxBenefit != null) 'не більше ${uah(o.maxBenefit!)}',
    if (o.excludes.isNotEmpty) 'крім: ${o.excludes.join(', ')}',
    if (o.pointsCost > 0)
      '${o.pointsCost} ${programById(o.programId)?.pointsName ?? 'балів'}',
    if (o.validUntil != null) 'до ${date(o.validUntil!)}',
  ];
  return parts.join(' · ');
}

String _num(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toString();

/// Інструкція «що зробити» для кроку розрахунку.
String stepInstruction(Step s) {
  final o = s.offer;
  final program = programById(o.programId);
  final name = program?.name ?? o.programId;
  final pts = program?.pointsName ?? 'бали';
  switch (o.type) {
    case BenefitType.percentOff:
    case BenefitType.fixedOff:
      final get = o.pointsCost > 0
          ? 'Обміняйте ${o.pointsCost} ($pts) у «$name» на «${o.title}»'
          : '«${o.title}» ($name)';
      final how = switch (o.redemption) {
        Redemption.link => 'перейдіть у магазин за посиланням',
        Redemption.automatic => 'знижка застосується автоматично',
        Redemption.code =>
          o.code != null
              ? 'введіть промокод ${o.code}'
              : 'введіть промокод на сайті',
      };
      return '$get, $how: −${uah(s.amount)}';
    case BenefitType.bonusPayment:
      return 'Оплатіть ${uah(s.amount)} бонусами ($name)';
    case BenefitType.cashbackPercent:
      if (program?.kind == ProgramKind.cardCashback) {
        return 'Платіть карткою $name: повернеться ${uah(s.amount)}';
      }
      return 'Зайдіть у магазин через $name: кешбек ${uah(s.amount)}';
  }
}
