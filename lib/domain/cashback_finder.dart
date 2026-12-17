import 'catalog.dart';
import 'models.dart';

/// Операція з виписки monobank. Суми — в копійках.
class StatementItem {
  final DateTime time;
  final String description;
  final String? counterName;
  final int mcc;
  final bool hold;

  /// Від'ємна — списання.
  final int amount;
  final int cashbackAmount;

  const StatementItem({
    required this.time,
    required this.description,
    required this.mcc,
    required this.amount,
    required this.cashbackAmount,
    this.counterName,
    this.hold = false,
  });

  factory StatementItem.fromJson(Map<String, dynamic> j) => StatementItem(
    time: DateTime.fromMillisecondsSinceEpoch((j['time'] as int) * 1000),
    description: j['description'] as String? ?? '',
    counterName: j['counterName'] as String?,
    mcc: j['mcc'] as int? ?? 0,
    hold: j['hold'] as bool? ?? false,
    amount: j['amount'] as int? ?? 0,
    cashbackAmount: j['cashbackAmount'] as int? ?? 0,
  );
}

/// Знайдений у виписці кешбек, готовий стати знижкою.
class CashbackSuggestion {
  final Offer offer;

  /// Скільки покупок з кешбеком це підтверджують і скільки кешбеку дали, грн.
  final int purchases;
  final double cashbackTotal;

  const CashbackSuggestion({
    required this.offer,
    required this.purchases,
    required this.cashbackTotal,
  });
}

/// Категорії продавців (MCC), які відповідають нашим категоріям товарів.
const mccCategories = <String, Set<int>>{
  'electronics': {4812, 5045, 5065, 5732, 5734, 5946},
  'home': {
    5021, 5039, 5200, 5211, 5231, 5251, 5261, 5712, 5713, 5714, 5718, //
    5719, 5722, 5950,
  },
  'food': {5411, 5422, 5441, 5451, 5462, 5499, 5811, 5812, 5813, 5814},
  'leisure': {
    5815, 5816, 5817, 5818, 5945, 7832, 7841, 7911, 7922, 7929, 7932, //
    7933, 7941, 7991, 7992, 7993, 7994, 7996, 7997, 7998, 7999,
  },
};

/// Як магазини підписані у виписці.
final _storeNames = <String, RegExp>{
  'rozetka': RegExp(r'rozetka|розетка'),
  'comfy': RegExp(r'comfy|комфі|комфи'),
  'allo': RegExp(r'\ballo\b|алло'),
  'foxtrot': RegExp(r'foxtrot|фокстрот'),
  'moyo': RegExp(r'\bmoyo\b|мойо'),
  'ktc': RegExp(r'\bktc\b|ктс'),
  'epicentr': RegExp(r'epicentr|епіцентр|эпицентр'),
  'citrus': RegExp(r'citrus|ctrs|цитрус'),
};

String? storeOf(StatementItem i) {
  final text = '${i.description} ${i.counterName ?? ''}'.toLowerCase();
  for (final e in _storeNames.entries) {
    if (e.value.hasMatch(text)) return e.key;
  }
  return null;
}

String? categoryOf(int mcc) {
  for (final e in mccCategories.entries) {
    if (e.value.contains(mcc)) return e.key;
  }
  return null;
}

/// Вираховує з виписки, який кешбек дає картка в магазинах і категоріях.
///
/// Відсоток — медіана по покупках (окрема покупка може мати округлення чи
/// ліміт). Знижки діють до кінця місяця: категорії кешбеку monobank
/// змінюються щомісяця.
({List<CashbackSuggestion> suggestions, int unmatched}) findCashback(
  List<StatementItem> items, {
  required DateTime now,
}) {
  final byStore = <String, List<StatementItem>>{};
  final byCategory = <String, List<StatementItem>>{};
  var unmatched = 0;
  for (final i in items) {
    if (i.hold || i.amount >= 0 || i.cashbackAmount <= 0) continue;
    final store = storeOf(i);
    final category = categoryOf(i.mcc);
    if (store != null) {
      byStore.putIfAbsent(store, () => []).add(i);
    } else if (category != null) {
      byCategory.putIfAbsent(category, () => []).add(i);
    } else {
      unmatched++;
    }
  }

  final until = DateTime(now.year, now.month + 1, 0);
  CashbackSuggestion make(
    String id,
    String where,
    List<StatementItem> list,
    Offer Function(String id, String title, double rate) build,
  ) {
    final rate = _niceRate(
      _median([for (final i in list) i.cashbackAmount / -i.amount * 100]),
    );
    return CashbackSuggestion(
      offer: build(
        'monobank-auto-$id',
        'Кешбек ${_pct(rate)}% $where (з виписки monobank)',
        rate,
      ),
      purchases: list.length,
      cashbackTotal: list.fold(0, (s, i) => s + i.cashbackAmount) / 100,
    );
  }

  Offer offer(
    String id,
    String title,
    double rate, {
    Set<String> storeIds = const {},
    Set<String> cats = const {},
  }) => Offer(
    id: id,
    programId: 'monobank',
    title: title,
    type: BenefitType.cashbackPercent,
    value: rate,
    storeIds: storeIds,
    categories: cats,
    validUntil: until,
    redemption: Redemption.automatic,
  );

  final result = [
    for (final e in byStore.entries)
      make(
        'store-${e.key}',
        'у ${storeById(e.key)?.name ?? e.key}',
        e.value,
        (id, t, r) => offer(id, t, r, storeIds: {e.key}),
      ),
    for (final e in byCategory.entries)
      make(
        'cat-${e.key}',
        '— ${categories[e.key] ?? e.key}',
        e.value,
        (id, t, r) => offer(id, t, r, cats: {e.key}),
      ),
  ]..sort((a, b) => b.offer.value.compareTo(a.offer.value));
  return (suggestions: result, unmatched: unmatched);
}

double _median(List<double> v) {
  final s = [...v]..sort();
  final m = s.length ~/ 2;
  return s.length.isOdd ? s[m] : (s[m - 1] + s[m]) / 2;
}

/// 4.98 → 5: кешбек рахується від суми в копійках з округленням.
double _niceRate(double r) {
  final whole = r.roundToDouble();
  if ((r - whole).abs() < 0.15) return whole;
  return (r * 10).roundToDouble() / 10;
}

String _pct(double r) =>
    r == r.roundToDouble() ? r.toInt().toString() : r.toStringAsFixed(1);
