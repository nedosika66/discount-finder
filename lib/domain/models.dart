/// Базові моделі: магазини, програми лояльності, знижки й результати розрахунку.
library;

/// Магазин, у якому можна купити товар.
class Store {
  final String id;
  final String name;
  final String domain;

  const Store({required this.id, required this.name, required this.domain});
}

/// Вид програми лояльності.
enum ProgramKind {
  /// Бали обмінюються на промокоди партнерів (Укрзалізниця, Нова пошта, ПУМБ…).
  pointsExchange,

  /// Кешбек банківської картки (monobank…).
  cardCashback,

  /// Кешбек-сервіс, що працює через посилання (LetyShops, партнери Нової пошти…).
  referralCashback,

  /// Бонуси самого магазину, якими можна оплатити частину покупки.
  storeBonus,

  /// Клуб із промокодами без балів (IT Club…).
  membership,
}

/// Програма лояльності з каталогу.
class LoyaltyProgram {
  final String id;
  final String name;
  final ProgramKind kind;

  /// Назва балів, напр. «бали УЗ», «боксики». Null, якщо програма без балів.
  final String? pointsName;

  /// Для бонусів магазину: id магазину, де їх можна витратити.
  final String? storeId;

  const LoyaltyProgram({
    required this.id,
    required this.name,
    required this.kind,
    this.pointsName,
    this.storeId,
  });
}

/// «Слот» у замовленні. В одному замовленні може бути не більше однієї
/// знижки на слот: один промокод, одна оплата бонусами, одна картка,
/// один кешбек-сервіс.
enum Slot { promoCode, storeBonus, paymentCashback, referralCashback }

/// Як отримати / застосувати знижку.
enum Redemption {
  /// Ввести промокод на сайті магазину.
  code,

  /// Перейти в магазин за посиланням.
  link,

  /// Діє автоматично (оплата карткою, бонуси в кабінеті).
  automatic,
}

/// Що саме дає знижка.
enum BenefitType {
  /// Відсоток від ціни.
  percentOff,

  /// Фіксована сума, грн.
  fixedOff,

  /// Відсоток кешбеку від сплаченої суми.
  cashbackPercent,

  /// Оплата частини покупки бонусами (1 бонус = 1 грн), до [Offer.maxSharePercent]
  /// від ціни.
  bonusPayment,
}

/// Одна конкретна знижка / пропозиція.
class Offer {
  final String id;
  final String programId;
  final String title;
  final BenefitType type;

  /// Відсоток або сума в гривнях залежно від [type].
  final double value;

  /// Магазини, де діє. Порожньо — у всіх.
  final Set<String> storeIds;

  /// Категорії товарів, де діє. Порожньо — на все.
  final Set<String> categories;

  /// Мінімальна сума замовлення, грн.
  final double minOrder;

  /// Максимальна ціна товару, на який діє знижка, грн (напр. «на товари
  /// до 1000 ₴»).
  final double? maxOrder;

  /// Види товарів, на які діє (див. `productKinds` у каталозі), напр.
  /// `accessories`. Порожньо — на будь-які.
  final Set<String> productKinds;

  /// Слова в назві товару, на які знижка не діє (бренди, типи товарів).
  final List<String> excludes;

  /// Максимальна знижка або кешбек, грн.
  final double? maxBenefit;

  /// Для [BenefitType.bonusPayment]: яку частку ціни можна покрити бонусами.
  final double maxSharePercent;

  /// Скільки балів програми коштує отримати цю знижку (0 — безкоштовно).
  final int pointsCost;

  final DateTime? validUntil;
  final Redemption redemption;

  /// Промокод (якщо вже отриманий) або посилання.
  final String? code;
  final String? url;

  /// Слоти, з якими ця знижка НЕ поєднується.
  final Set<Slot> notCombinableWith;

  /// Чи діє лише на товари, які продає сам магазин (не сторонні продавці
  /// маркетплейса). Null — за замовчуванням, див. [onlyStoreGoods].
  final bool? storeGoodsOnly;

  /// Для пропозицій зі спільного каталогу: коли умови востаннє перевірено.
  /// Null — знижку додав сам користувач.
  final DateTime? catalogChecked;

  /// Умови й пояснення словами (з каталогу).
  final String? note;

  /// Де діє, якщо це не магазин із пошуку цін: «Сільпо», «ОККО»,
  /// кав'ярня… Для таких знижок ціни не шукаються, їх показує вкладка
  /// «Пропозиції».
  final String? merchant;

  /// Група для перегляду, як у програмі: «Їжа та напої», «Транспорт»…
  final String? group;

  /// Місто, якщо пропозиція діє лише там.
  final String? city;

  bool get fromCatalog => catalogChecked != null;

  const Offer({
    required this.id,
    required this.programId,
    required this.title,
    required this.type,
    required this.value,
    this.storeIds = const {},
    this.categories = const {},
    this.minOrder = 0,
    this.maxOrder,
    this.productKinds = const {},
    this.excludes = const [],
    this.maxBenefit,
    this.maxSharePercent = 100,
    this.pointsCost = 0,
    this.validUntil,
    this.redemption = Redemption.code,
    this.code,
    this.url,
    this.notCombinableWith = const {},
    this.storeGoodsOnly,
    this.catalogChecked,
    this.note,
    this.merchant,
    this.group,
    this.city,
  });

  /// Чи діє знижка на товар з такою назвою (вид товару й винятки).
  bool appliesToTitle(String title, Set<String> kinds) {
    if (productKinds.isNotEmpty && !productKinds.any(kinds.contains)) {
      return false;
    }
    final t = title.toLowerCase();
    return !excludes.any((w) => t.contains(w.toLowerCase()));
  }

  /// За замовчуванням промокоди й бонуси конкретних магазинів діють лише
  /// на товари самого магазину, а кешбеки — на все.
  bool get onlyStoreGoods =>
      storeGoodsOnly ??
      (storeIds.isNotEmpty && type != BenefitType.cashbackPercent);

  Slot slotFor(ProgramKind kind) {
    switch (type) {
      case BenefitType.percentOff:
      case BenefitType.fixedOff:
        return Slot.promoCode;
      case BenefitType.bonusPayment:
        return Slot.storeBonus;
      case BenefitType.cashbackPercent:
        return kind == ProgramKind.cardCashback
            ? Slot.paymentCashback
            : Slot.referralCashback;
    }
  }

  bool isValidOn(DateTime day) =>
      validUntil == null || !day.isAfter(validUntil!);

  Map<String, dynamic> toJson() => {
    'id': id,
    'programId': programId,
    'title': title,
    'type': type.name,
    'value': value,
    'storeIds': storeIds.toList(),
    'categories': categories.toList(),
    'minOrder': minOrder,
    if (maxOrder != null) 'maxOrder': maxOrder,
    if (productKinds.isNotEmpty) 'productKinds': productKinds.toList(),
    if (excludes.isNotEmpty) 'excludes': excludes,
    'maxBenefit': maxBenefit,
    'maxSharePercent': maxSharePercent,
    'pointsCost': pointsCost,
    'validUntil': validUntil?.toIso8601String(),
    'redemption': redemption.name,
    'code': code,
    'url': url,
    'notCombinableWith': notCombinableWith.map((s) => s.name).toList(),
    if (storeGoodsOnly != null) 'storeGoodsOnly': storeGoodsOnly,
    if (catalogChecked != null)
      'checked': catalogChecked!.toIso8601String().substring(0, 10),
    if (note != null) 'note': note,
    if (merchant != null) 'merchant': merchant,
    if (group != null) 'group': group,
    if (city != null) 'city': city,
  };

  factory Offer.fromJson(Map<String, dynamic> j) => Offer(
    id: j['id'] as String,
    programId: j['programId'] as String,
    title: j['title'] as String,
    type: BenefitType.values.byName(j['type'] as String),
    value: (j['value'] as num).toDouble(),
    storeIds: {...(j['storeIds'] as List? ?? []).cast<String>()},
    categories: {...(j['categories'] as List? ?? []).cast<String>()},
    minOrder: (j['minOrder'] as num? ?? 0).toDouble(),
    maxOrder: (j['maxOrder'] as num?)?.toDouble(),
    productKinds: {...(j['productKinds'] as List? ?? []).cast<String>()},
    excludes: [...(j['excludes'] as List? ?? []).cast<String>()],
    maxBenefit: (j['maxBenefit'] as num?)?.toDouble(),
    maxSharePercent: (j['maxSharePercent'] as num? ?? 100).toDouble(),
    pointsCost: (j['pointsCost'] as num? ?? 0).toInt(),
    validUntil: j['validUntil'] == null
        ? null
        : DateTime.parse(j['validUntil'] as String),
    redemption: Redemption.values.byName(j['redemption'] as String? ?? 'code'),
    code: j['code'] as String?,
    url: j['url'] as String?,
    notCombinableWith: {
      ...(j['notCombinableWith'] as List? ?? []).map(
        (s) => Slot.values.byName(s as String),
      ),
    },
    storeGoodsOnly: j['storeGoodsOnly'] as bool?,
    catalogChecked: j['checked'] == null
        ? null
        : DateTime.parse(j['checked'] as String),
    note: j['note'] as String?,
    merchant: j['merchant'] as String?,
    group: j['group'] as String?,
    city: j['city'] as String?,
  );
}

/// Пропозиція товару в магазині (результат пошуку цін).
/// Хто продає товар. На маркетплейсах (Rozetka, Алло, Епіцентр) це може
/// бути сторонній продавець, і промокоди магазину на такий товар не діють.
enum SellerKind {
  /// Сам магазин.
  store,

  /// Сторонній продавець (або окремий напрям магазину, як RozetkaEU).
  partner,

  /// Невідомо: магазин не показує продавця у видачі.
  unknown,
}

class PriceOffer {
  final String storeId;
  final String productTitle;
  final double price;
  final String category;
  final String? url;

  /// Назва продавця, якщо магазин її показує.
  final String? seller;
  final SellerKind sellerKind;

  const PriceOffer({
    required this.storeId,
    required this.productTitle,
    required this.price,
    required this.category,
    this.url,
    this.seller,
    this.sellerKind = SellerKind.store,
  });

  PriceOffer withCategory(String category) => PriceOffer(
    storeId: storeId,
    productTitle: productTitle,
    price: price,
    category: category,
    url: url,
    seller: seller,
    sellerKind: sellerKind,
  );
}

/// Один крок у розбивці розрахунку.
class Step {
  final Offer offer;

  /// Скільки гривень дав цей крок (знижка, оплата бонусами або кешбек).
  final double amount;

  const Step(this.offer, this.amount);
}

/// Найкращий спосіб купити товар в одному магазині.
class PurchasePlan {
  final PriceOffer priceOffer;
  final List<Step> steps;

  /// Скільки заплатити на касі.
  final double payNow;

  /// Скільки повернеться кешбеком пізніше.
  final double cashback;

  /// Скільки балів кожної програми буде витрачено.
  final Map<String, int> pointsSpent;

  const PurchasePlan({
    required this.priceOffer,
    required this.steps,
    required this.payNow,
    required this.cashback,
    required this.pointsSpent,
  });

  /// Підсумкова вартість з урахуванням кешбеку.
  double get effectivePrice => payNow - cashback;

  double get saving => priceOffer.price - effectivePrice;
}
