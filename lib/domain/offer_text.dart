import 'catalog.dart';
import 'models.dart';

/// Що вдалося прочитати з тексту пропозиції (наприклад, розпізнаного
/// зі скріншота). Усе необов'язкове: користувач перевіряє й доповнює.
class OfferDraft {
  final String? programId;
  final String title;
  final BenefitType? type;
  final double? value;
  final Set<String> storeIds;
  final Set<String> categories;
  final double minOrder;
  final double? maxBenefit;
  final int pointsCost;
  final DateTime? validUntil;
  final String? code;

  const OfferDraft({
    this.programId,
    this.title = '',
    this.type,
    this.value,
    this.storeIds = const {},
    this.categories = const {},
    this.minOrder = 0,
    this.maxBenefit,
    this.pointsCost = 0,
    this.validUntil,
    this.code,
  });

  /// Скільки полів заповнено — щоб сказати, чи щось взагалі знайшлося.
  int get found => [
        programId,
        type,
        code,
        validUntil,
        if (storeIds.isNotEmpty) 1,
        if (minOrder > 0) 1,
        maxBenefit,
        if (pointsCost > 0) 1,
      ].whereType<Object>().length;

  /// Знижка для вікна редагування. [fallbackProgram] — якщо програму
  /// не впізнано.
  Offer toOffer({required String id, required String fallbackProgram}) {
    final program = programById(programId ?? fallbackProgram)!;
    final cashback = program.kind == ProgramKind.cardCashback ||
        program.kind == ProgramKind.referralCashback;
    // Відсоток кешбеку в програмі без кешбеку — це знижка у відсотках.
    final kind = cashback
        ? BenefitType.cashbackPercent
        : type == BenefitType.cashbackPercent
            ? BenefitType.percentOff
            : type ?? BenefitType.fixedOff;
    return Offer(
      id: id,
      programId: program.id,
      title: title,
      type: kind,
      value: value ?? 0,
      storeIds: storeIds.isEmpty && program.storeId != null
          ? {program.storeId!}
          : storeIds,
      categories: categories,
      minOrder: minOrder,
      maxBenefit: maxBenefit,
      pointsCost: pointsCost,
      validUntil: validUntil,
      redemption: program.kind == ProgramKind.cardCashback
          ? Redemption.automatic
          : code != null
              ? Redemption.code
              : Redemption.automatic,
      code: code,
    );
  }
}

/// Розбирає текст пропозиції. [texts] — варіанти того самого тексту
/// (розпізнавання різними мовами); перший — основний.
///
/// Windows не має розпізнавання українською, тож основний текст —
/// російською: числа, відсотки, дати й коди читаються добре, а слова
/// з «і», «ї», «є» можуть зникнути. Тому назви шукаємо в усіх варіантах,
/// зокрема в англійському, перекладаючи схожі латинські літери.
OfferDraft parseOfferText(List<String> texts, {required DateTime now}) {
  if (texts.isEmpty) return const OfferDraft();
  final main = _normalize(texts.first);
  final all = [
    for (final t in texts) ...[_normalize(t), _fold(_normalize(t))],
  ].join('\n');
  final lower = main.toLowerCase();

  final cashback = RegExp(r'кешб|кэшб|cashback').hasMatch(all.toLowerCase());
  final percent = RegExp(r'(\d{1,2}(?:[.,]\d{1,2})?)\s*%').firstMatch(main);

  double? fixed;
  String? fixedText;
  double minOrder = 0;
  double? maxBenefit;
  for (final m in RegExp(r'(\d+(?:[.,]\d{1,2})?)\s*(?:грн|uah)', caseSensitive: false)
      .allMatches(main)) {
    final v = _num(m.group(1)!);
    final before = lower.substring((m.start - 32).clamp(0, m.start), m.start);
    if (RegExp(r'(від|вiд|от|мінімальн|минимальн|сума замовлення|'
            r'сумма заказа|замовленн[яі]|заказ[еа]?|покупк[иуі]|чек[уа]?)\s*$')
        .hasMatch(before)) {
      if (minOrder == 0) minOrder = v;
    } else if (RegExp(r'(більше|больше|не|максимум|макс\.?|до)\s*$')
        .hasMatch(before)) {
      maxBenefit ??= v;
    } else {
      fixedText ??= m.group(0);
      fixed ??= v;
    }
  }

  BenefitType? type;
  double? value;
  if (percent != null) {
    type = cashback ? BenefitType.cashbackPercent : BenefitType.percentOff;
    value = _num(percent.group(1)!);
  } else if (fixed != null) {
    type = cashback ? null : BenefitType.fixedOff;
    value = cashback ? null : fixed;
  }
  if (type == BenefitType.fixedOff) maxBenefit = null;

  final points = RegExp(
          r'(\d+)\s*(бал|бонус|боксик|серд|сердец|обіймаш|обнимаш|бофон)',
          caseSensitive: false)
      .firstMatch(main);

  return OfferDraft(
    programId: _program(all.toLowerCase(), cashback),
    title: _title(main, percent?.group(0) ?? fixedText),
    type: type,
    value: value,
    storeIds: storesInText(all).toSet(),
    categories: _categories(all.toLowerCase()),
    minOrder: minOrder,
    maxBenefit: maxBenefit,
    pointsCost: points == null ? 0 : int.parse(points.group(1)!),
    validUntil: _date(texts.map(_normalize).join('\n').toLowerCase(), now),
    code: _code(texts),
  );
}

String _normalize(String t) => t
    .replaceAll('₴', ' грн')
    .replaceAll('\u00a0', ' ')
    .replaceAllMapped(
        RegExp(r'(\d)[ \u202f](\d{3})(?!\d)'), (m) => '${m[1]}${m[2]}')
    .replaceAllMapped(RegExp(r'rp[hн]', caseSensitive: false), (_) => 'грн');

/// Латинські літери, схожі на кириличні: так англійське розпізнавання
/// «пише» українські слова (EniueHTpi → Епіиентрі).
const _lookalikes = {
  'A': 'А', 'B': 'В', 'C': 'С', 'E': 'Е', 'H': 'Н', 'K': 'К', 'M': 'М', //
  'O': 'О', 'P': 'Р', 'T': 'Т', 'X': 'Х', 'Y': 'У', 'a': 'а', 'c': 'с',
  'e': 'е', 'o': 'о', 'p': 'р', 'x': 'х', 'y': 'у', 'i': 'і', 'n': 'п',
  'u': 'и', 'r': 'г', '6': 'б', '3': 'з',
};

String _fold(String t) =>
    t.split('').map((c) => _lookalikes[c] ?? c).join();

double _num(String s) => double.parse(s.replaceAll(',', '.'));

String? _program(String t, bool cashback) {
  if (RegExp(r'укрзал|залізн|зализн|обіймаш|обнимаш').hasMatch(t)) return 'uz';
  if (RegExp(r'нова пошта|новая почта|нової пошти|новой почты|боксик')
      .hasMatch(t)) {
    return cashback ? 'novaposhta_cashback' : 'novaposhta';
  }
  if (RegExp(r'пумб|pumb').hasMatch(t)) return 'pumb';
  if (RegExp(r'ощад|oschad').hasMatch(t)) return 'oschad';
  if (RegExp(r'fishka|фішк|фишк').hasMatch(t)) return 'fishka';
  if (RegExp(r'lokal|бофон').hasMatch(t)) return 'lokal';
  if (RegExp(r'monobank|монобанк').hasMatch(t)) return 'monobank';
  if (RegExp(r'letyshops|летішопс|летишопс').hasMatch(t)) return 'letyshops';
  if (RegExp(r'it ?club').hasMatch(t)) return 'itclub';
  return null;
}

Set<String> _categories(String t) => {
      if (RegExp(r'технік|техник|електрон|электрон|гаджет|смартфон|ноутбук')
          .hasMatch(t))
        'electronics',
      if (RegExp(r'меблі|мебел|дім|для дому|для дома|посуд').hasMatch(t))
        'home',
      if (RegExp(r'продукт|кафе|ресторан|доставка їжі|супермаркет')
          .hasMatch(t))
        'food',
      if (RegExp(r'кіно|кино|театр|концерт|розваг|развлеч').hasMatch(t))
        'leisure',
    };

String _title(String text, String? key) {
  final lines = text
      .split('\n')
      .map((l) => l.trim())
      .where((l) => l.length >= 3)
      .toList();
  if (lines.isEmpty) return '';
  final line = key == null
      ? lines.first
      : lines.firstWhere((l) => l.contains(key), orElse: () => lines.first);
  return line.length <= 70 ? line : '${line.substring(0, 67)}…';
}

const _months = {
  'січ': 1, 'янв': 1, 'лют': 2, 'фев': 2, 'бер': 3, 'мар': 3, //
  'кві': 4, 'кви': 4, 'апр': 4, 'тра': 5, 'мая': 5, 'чер': 6, 'июн': 6,
  'лип': 7, 'июл': 7, 'сер': 8, 'авг': 8, 'вер': 9, 'сен': 9, 'жов': 10,
  'окт': 10, 'лис': 11, 'ноя': 11, 'гру': 12, 'дек': 12,
};

/// Дата закінчення: спершу після «до», інакше найпізніша з тексту.
DateTime? _date(String t, DateTime now) {
  final found = <(DateTime, bool)>[];
  void add(int d, int m, int? y, int at) {
    if (m < 1 || m > 12 || d < 1 || d > 31) return;
    var year = y == null ? now.year : (y < 100 ? 2000 + y : y);
    var date = DateTime(year, m, d);
    if (y == null && date.isBefore(DateTime(now.year, now.month, now.day))) {
      date = DateTime(year + 1, m, d);
    }
    final before = t.substring((at - 12).clamp(0, at), at);
    found.add((date, RegExp(r'(до|по|until)\s*$').hasMatch(before)));
  }

  for (final m in RegExp(r'(?<!\d)(\d{1,2})[./](\d{1,2})(?:[./](\d{2,4}))?(?![\d%])(?!\s*(?:грн|uah))')
      .allMatches(t)) {
    add(int.parse(m[1]!), int.parse(m[2]!),
        m[3] == null ? null : int.parse(m[3]!), m.start);
  }
  for (final m in RegExp(r'(?<!\d)(\d{1,2})\s+(\p{L}{3})\p{L}*(?:\s+(\d{4}))?',
          unicode: true)
      .allMatches(t)) {
    final month = _months[m[2]!];
    if (month != null) {
      add(int.parse(m[1]!), month, m[3] == null ? null : int.parse(m[3]!),
          m.start);
    }
  }
  if (found.isEmpty) return null;
  final until = found.where((f) => f.$2).toList();
  final pool = until.isEmpty ? found : until;
  return pool.map((f) => f.$1).reduce((a, b) => a.isAfter(b) ? a : b);
}

/// Промокод: латиниця й цифри після слова «промокод»/«код», інакше
/// окреме слово великими літерами з цифрами.
String? _code(List<String> texts) {
  final after = RegExp(
      r'(?:промокод|промо-код|код|promo ?code|code)\s*[:\-–—]?\s*([A-Za-z0-9][A-Za-z0-9_-]{3,24})',
      caseSensitive: false);
  final standalone = RegExp(r'(?<![\w-])(?=[A-Z0-9_-]*\d)(?=[A-Z0-9_-]*[A-Z])[A-Z0-9][A-Z0-9_-]{4,24}(?![\w-])');
  for (final t in texts) {
    final m = after.firstMatch(t);
    if (m != null && RegExp(r'[A-Za-z]').hasMatch(m[1]!)) return m[1]!.toUpperCase();
  }
  for (final t in texts) {
    final m = standalone.firstMatch(t);
    if (m != null) return m[0];
  }
  return null;
}
