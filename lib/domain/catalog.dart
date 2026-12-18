import 'models.dart';

/// Магазини, з яких стартує пошук цін.
const stores = <Store>[
  Store(id: 'rozetka', name: 'Rozetka', domain: 'rozetka.com.ua'),
  Store(id: 'comfy', name: 'Comfy', domain: 'comfy.ua'),
  Store(id: 'allo', name: 'Алло', domain: 'allo.ua'),
  Store(id: 'foxtrot', name: 'Фокстрот', domain: 'foxtrot.com.ua'),
  Store(id: 'moyo', name: 'MOYO', domain: 'moyo.ua'),
  Store(id: 'ktc', name: 'KTC', domain: 'ktc.ua'),
  Store(id: 'epicentr', name: 'Епіцентр', domain: 'epicentrk.ua'),
  Store(id: 'citrus', name: 'Цитрус', domain: 'ctrs.com.ua'),
];

/// Як магазини називають у текстах: виписках, пропозиціях, скріншотах.
final _storeNames = <String, RegExp>{
  'rozetka': RegExp(r'rozetka|розетк'),
  'comfy': RegExp(r'comfy|комф[іиi]'),
  'allo': RegExp(r'(?<![\p{L}])(allo|алло)(?![\p{L}])', unicode: true),
  'foxtrot': RegExp(r'foxtrot|ф?окстрот'),
  'moyo': RegExp(r'(?<![\p{L}])(moyo|мойо)(?![\p{L}])', unicode: true),
  'ktc': RegExp(r'(?<![\p{L}])(ktc|ктс)(?![\p{L}])', unicode: true),
  'epicentr': RegExp(r'epicentr|еп[іиi][цuи]ентр|эпицентр'),
  'citrus': RegExp(r'citrus|ctrs|ц?[иi1]трус'),
};

/// Магазини, згадані в тексті, у порядку каталогу.
List<String> storesInText(String text) {
  final t = text.toLowerCase();
  return [
    for (final e in _storeNames.entries)
      if (e.value.hasMatch(t)) e.key,
  ];
}

Store? storeById(String id) {
  for (final s in stores) {
    if (s.id == id) return s;
  }
  return null;
}

/// Категорії товарів (спрощено, щоб прив'язувати знижки).
const categories = <String, String>{
  'electronics': 'Техніка та електроніка',
  'home': 'Дім та затишок',
  'food': 'Їжа та напої',
  'leisure': 'Дозвілля',
  'other': 'Інше',
};

/// Види товарів для умов на кшталт «лише на аксесуари». Визначаються
/// за назвою товару.
const productKindNames = <String, String>{'accessories': 'Аксесуари'};

final _productKinds = <String, RegExp>{
  'accessories': RegExp(
    r'чохол|чехол|cover|case(?![\p{L}])|захисн\p{L}* скло|скло захисн|плівк|'
    r'кабель|cable|заряд|адаптер|павербанк|power ?bank|тримач|ремінец|'
    r'стилус|карта пам|флешк|флеш-накопичувач',
    unicode: true,
  ),
};

/// Види товару за назвою, напр. {'accessories'} для «Чохол для iPhone 16».
Set<String> productKindsOf(String title) {
  final t = title.toLowerCase();
  return {
    for (final e in _productKinds.entries)
      if (e.value.hasMatch(t)) e.key,
  };
}

/// Каталог програм лояльності. Користувач лише вмикає ті, що в нього є.
const programs = <LoyaltyProgram>[
  LoyaltyProgram(
    id: 'uz',
    name: 'Укрзалізниця — Залізні друзі',
    kind: ProgramKind.pointsExchange,
    pointsName: 'бали УЗ',
  ),
  LoyaltyProgram(
    id: 'novaposhta',
    name: 'Нова пошта — Доставка бонусів',
    kind: ProgramKind.pointsExchange,
    pointsName: 'боксики',
  ),
  LoyaltyProgram(
    id: 'novaposhta_cashback',
    name: 'Нова пошта — кешбек у партнерів',
    kind: ProgramKind.referralCashback,
  ),
  LoyaltyProgram(id: 'itclub', name: 'IT Club', kind: ProgramKind.membership),
  LoyaltyProgram(
    id: 'pumb',
    name: 'ПУМБ — серця',
    kind: ProgramKind.pointsExchange,
    pointsName: 'серця',
  ),
  LoyaltyProgram(
    id: 'oschad',
    name: 'Ощадбанк — Мої бонуси',
    kind: ProgramKind.pointsExchange,
    pointsName: 'бонуси',
  ),
  LoyaltyProgram(
    id: 'fishka',
    name: 'Fishka',
    kind: ProgramKind.pointsExchange,
    pointsName: 'бали',
  ),
  LoyaltyProgram(
    id: 'lokal',
    name: 'Lokal (!FEST)',
    kind: ProgramKind.pointsExchange,
    pointsName: 'бофони',
  ),
  LoyaltyProgram(
    id: 'monobank',
    name: 'monobank — кешбек',
    kind: ProgramKind.cardCashback,
  ),
  LoyaltyProgram(
    id: 'letyshops',
    name: 'LetyShops',
    kind: ProgramKind.referralCashback,
  ),
  LoyaltyProgram(
    id: 'rozetka_club',
    name: 'Rozetka — бонуси',
    kind: ProgramKind.storeBonus,
    pointsName: 'бонуси',
    storeId: 'rozetka',
  ),
  LoyaltyProgram(
    id: 'comfy_bonus',
    name: 'Comfy — бонуси',
    kind: ProgramKind.storeBonus,
    pointsName: 'бонуси',
    storeId: 'comfy',
  ),
  LoyaltyProgram(
    id: 'allo_bonus',
    name: 'Алло — бонуси',
    kind: ProgramKind.storeBonus,
    pointsName: 'бонусні гривні',
    storeId: 'allo',
  ),
];

LoyaltyProgram? programById(String id) {
  for (final p in programs) {
    if (p.id == id) return p;
  }
  return null;
}
