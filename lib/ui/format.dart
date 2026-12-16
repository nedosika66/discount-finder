import 'package:intl/intl.dart';

import '../domain/catalog.dart';
import '../domain/models.dart';

final _money = NumberFormat.decimalPatternDigits(locale: 'uk', decimalDigits: 0);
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
        Redemption.code => o.code != null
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
