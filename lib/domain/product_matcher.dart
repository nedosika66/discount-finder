import 'models.dart';

/// Один товар, знайдений в одному чи кількох магазинах.
class ProductGroup {
  final String title;
  final List<PriceOffer> offers;

  const ProductGroup({required this.title, required this.offers});

  int get storeCount => offers.map((o) => o.storeId).toSet().length;

  double get minPrice =>
      offers.map((o) => o.price).reduce((a, b) => a < b ? a : b);
}

/// Прибирає нерелевантне й об'єднує однакові товари різних магазинів.
///
/// [offers] — у порядку видачі кожного магазину. Групи впорядковані за
/// кількістю магазинів, потім за місцем у видачі; аксесуари — в кінці, якщо
/// шукали не аксесуар.
///
/// Колір не розрізняємо: повна назва видна в кожній пропозиції магазину.
List<ProductGroup> groupOffers(String query, List<PriceOffer> offers) {
  final wanted = ProductKey(query);
  final position = <String, int>{};
  final groups = <_Group>[];
  for (final o in offers) {
    final pos = position.update(o.storeId, (p) => p + 1, ifAbsent: () => 0);
    final key = ProductKey(o.productTitle);
    if (!wanted.isFoundIn(key)) continue;
    _Group? home;
    for (final g in groups) {
      if (g.key.isSameProduct(key)) {
        home = g;
        break;
      }
    }
    if (home == null) groups.add(home = _Group(key));
    home.offers.add(o);
    if (pos < home.bestPosition) home.bestPosition = pos;
  }
  final result = [
    for (final g in groups)
      (
        last: g.key.isAccessory && !wanted.isAccessory,
        position: g.bestPosition,
        group: ProductGroup(title: _title(g.offers), offers: g.offers),
      ),
  ]..sort((a, b) {
      if (a.last != b.last) return a.last ? 1 : -1;
      final c = b.group.storeCount.compareTo(a.group.storeCount);
      return c != 0 ? c : a.position.compareTo(b.position);
    });
  return [for (final r in result) r.group];
}

/// Найкоротша назва без кольору й артикулу — їх у групі багато різних.
String _title(List<PriceOffer> offers) {
  final shortest = offers
      .map((o) => o.productTitle)
      .reduce((a, b) => b.length < a.length ? b : a);
  final clean = ProductKey.withoutColorAndCode(shortest);
  return clean.isEmpty ? shortest : clean;
}

class _Group {
  final ProductKey key;
  final List<PriceOffer> offers = [];
  int bestPosition = 1 << 30;

  _Group(this.key);
}

/// Розібрана назва товару: тип, модель, варіант, артикули.
class ProductKey {
  /// Вид товару («gamepad», «phone», «case»…). Null — не розпізнали.
  late final String? type;

  /// Артикули виробника. Збіг — точно той самий товар, а розбіжність нічого
  /// не означає: магазини беруть різні артикули.
  final Set<String> codes = {};

  /// Те, що має збігатися повністю: числа, пам'ять, Pro/Max/Slim…
  final Set<String> strict = {};

  /// Решта слів латиницею: бренд, назва моделі.
  final Set<String> words = {};

  /// Оперативна пам'ять, якщо вказана («8/128GB»).
  String? ram;

  /// Вживаний / відновлений.
  late final bool used;

  ProductKey(String title) {
    var s = title.toLowerCase().replaceAll('ё', 'е');
    type = _findType(s);
    used = _used.hasMatch(s);
    // «Bluetooth 5.2» — характеристика, а не модель.
    s = s.replaceAll(RegExp(r'\b(?:bluetooth|bt)\s*\d\.\d'), ' ');

    // Артикул у дужках: (MYE73SX/A), (1000050246).
    s = s.replaceAllMapped(RegExp(r'\(([^)]*)\)'), (m) {
      final inner = m[1]!.trim();
      if (_isCode(inner)) {
        codes.add(_compact(inner));
        return ' ';
      }
      return ' $inner ';
    });

    s = s
        .replaceAll(RegExp(r'play\s?station\s*(?=\d)|\bps\s+(?=\d)'), 'ps')
        .replaceAll(RegExp(r'гб(?![а-яіїєґ])'), 'gb')
        .replaceAll(RegExp(r'тб(?![а-яіїєґ])'), 'tb')
        .replaceAllMapped(
            RegExp(r'\b(\d+)\s+(gb|tb)\b'), (m) => '${m[1]}${m[2]}')
        .replaceAllMapped(RegExp(r'\b(\d+)(?:gb)?\s*[/+]\s*(\d+(?:gb|tb))\b'),
            (m) {
          ram = m[1];
          return m[2]!;
        })
        .replaceAllMapped(
            RegExp(r'\b(\d)(?:st|nd|rd|th)\b'), (m) => m[1]!);

    // «Геймпад DualSense для PS5 Pro»: сумісність не є частиною моделі, але
    // після неї буває назва видання. Для чохлів, скла й зарядок сумісність —
    // навпаки, головне.
    if (type != null && !_accessories.contains(type)) {
      final parts = s.split(_forWord);
      s = parts.first;
      if (type == 'gamepad') {
        s += parts.skip(1).join(' ').replaceAll(
            RegExp(r'/|\b(?:pro|slim|digital|edition)\b'), ' ');
      }
    }

    for (final raw in s.split(RegExp(r'[\s,;:()\[\]"«»|™®]+'))) {
      final t = _compact(raw);
      if (t.isEmpty || !RegExp(r'^[a-z0-9]+$').hasMatch(t)) continue;
      if (_noise.contains(t) || _colors.contains(t)) continue;
      if (type == 'gamepad' && _platforms.contains(t)) continue;
      if (RegExp(r'^\d{5,}$').hasMatch(t)) {
        codes.add(t);
      } else if (RegExp(r'\d').hasMatch(t) || _variants.contains(t)) {
        strict.add(t);
      } else if (t.length > 1) {
        words.add(t);
      }
    }

    // «WH-1000XM5 WH1000XM5L.CE7»: друге — артикул тієї самої моделі.
    final longer = {
      for (final t in strict)
        if (strict.any((m) => m.length >= 5 && t != m && t.startsWith(m))) t,
    };
    strict.removeAll(longer);
    codes.addAll(longer);
  }

  bool get isAccessory => _accessories.contains(type);

  bool isSameProduct(ProductKey o) {
    if (used != o.used) return false;
    if (codes.intersection(o.codes).isNotEmpty) return true;
    if (type != null && o.type != null && type != o.type) return false;
    if (ram != null && o.ram != null && ram != o.ram) return false;
    if (strict.length != o.strict.length || !strict.containsAll(o.strict)) {
      return false;
    }
    final brandA = words.intersection(_brands);
    final brandB = o.words.intersection(_brands);
    if (brandA.isNotEmpty &&
        brandB.isNotEmpty &&
        brandA.intersection(brandB).isEmpty) {
      return false;
    }
    final a = words.difference(_brands), b = o.words.difference(_brands);
    if (a.isEmpty && b.isEmpty) {
      // Лише бренд і числа — вистачає, тільки якщо є модель і бренд спільний.
      return strict.isNotEmpty && brandA.intersection(brandB).isNotEmpty;
    }
    return a.intersection(b).length / a.union(b).length >= 0.6;
  }

  /// Чи є в товарі все, що вказано в запиті.
  bool isFoundIn(ProductKey o) {
    if (type != null && o.type != null && type != o.type) return false;
    // «чохол iphone» ≠ iPhone, навіть якщо тип товару не розпізнано.
    if (_accessories.contains(type) && o.type == null) return false;
    if (codes.isNotEmpty && codes.intersection(o.codes).isEmpty) return false;
    final all = {...o.words, ...o.strict, ...o.codes};
    bool has(String t) {
      if (all.contains(t)) return true;
      if (RegExp(r'^\d+$').hasMatch(t)) {
        return all.contains('${t}gb') || all.contains('${t}tb');
      }
      // «1000xm5» ↔ «wh1000xm5»; короткі токени так порівнювати ризиковано.
      return t.length >= 4 && all.any((x) => x.contains(t));
    }

    // Бренд магазини іноді пропускають у назві.
    return strict.every(has) && words.difference(_brands).every(has);
  }

  static final _colorWords =
      RegExp('\\b(?:${_colors.join('|')})\\b', caseSensitive: false);

  static String withoutColorAndCode(String title) => title
      .replaceAllMapped(RegExp(r'\(([^)]*)\)'),
          (m) => _isCode(m[1]!.trim().toLowerCase()) ? '' : m[0]!)
      .replaceAll(_colorWords, '')
      .replaceAll(RegExp(r'\(\s*\)|\[\s*\]'), '')
      .replaceAllMapped(RegExp(r'([(\[])\s+|\s+([)\]])'),
          (m) => m[1] ?? m[2]!)
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'[\s/]+$'), '')
      .trim();

  static String _compact(String s) => s.replaceAll(RegExp(r'[-–/._+&!\x27’]'), '');

  static bool _isCode(String s) {
    if (s.contains(' ')) return false;
    final c = _compact(s);
    return c.length >= 5 &&
        RegExp(r'^[a-z0-9]+$').hasMatch(c) &&
        RegExp(r'\d').hasMatch(c) &&
        !RegExp(r'^\d+(gb|tb)$').hasMatch(c);
  }

  /// Вид товару — за словом, що стоїть у назві найраніше.
  static String? _findType(String s) {
    String? best;
    var at = 1 << 30;
    // «Щось для WH-1000XM5», де до «для» немає жодної моделі, — аксесуар.
    final i = s.indexOf(_forWord);
    if (i > 0 && !s.substring(0, i).contains(RegExp('[a-z]'))) {
      best = 'part';
      at = i;
    }
    for (final e in _types.entries) {
      final i = s.indexOf(e.value);
      if (i >= 0 && i < at) {
        at = i;
        best = e.key;
      }
    }
    return best;
  }

  static final _forWord =
      RegExp(r'(?<![а-яіїєґa-z])(?:для|for)(?![а-яіїєґa-z])');

  static const _start = r'(?<![а-яіїєґa-z])';

  static final _used = RegExp(
      '$_start(?:вживан|б/в|б/у|відновлен|уцін|refurbished|ref a|used|grade [abc])'
      // Позначки уцінки в Алло: (У1), (УТ).
      r'|\(у[т\d]\)');

  static final _types = <String, RegExp>{
    'gamepad': RegExp('$_start(?:геймпад|джойстик|контролер)'),
    'console': RegExp('$_start(?:ігрова консоль|ігрова приставка|консоль)'),
    'phone': RegExp('$_start(?:смартфон|мобільний телефон)'),
    'headphones': RegExp('$_start(?:навушники|гарнітура|bluetooth-гарнітура)'),
    'laptop': RegExp('$_start(?:ноутбук|ультрабук)'),
    'tablet': RegExp('$_start(?:планшет)'),
    'watch': RegExp('$_start(?:смарт-годинник|смарт годинник|годинник)'),
    'tv': RegExp('$_start(?:телевізор)'),
    'monitor': RegExp('$_start(?:монітор)'),
    'mouse': RegExp('$_start(?:миша|мишка)'),
    'keyboard': RegExp('$_start(?:клавіатура)'),
    'vacuum': RegExp('$_start(?:[а-яіїєґ-]*пилосос)'),
    'fridge': RegExp('$_start(?:холодильник)'),
    'washer': RegExp('$_start(?:пральна машина)'),
    // Аксесуари.
    'case': RegExp('$_start(?:чохол|чохли|кейс|накладк|бампер|панель)'),
    'glass': RegExp('$_start(?:захисне скло|захисна плівка|скло|плівка)'),
    'charger': RegExp('$_start(?:зарядн|док-станц|станція для заряд)'),
    'cable': RegExp('$_start(?:кабель|перехідник|адаптер)'),
    'sticker': RegExp('$_start(?:наліпк|наклейк|стікер|вініл)'),
    'holder': RegExp('$_start(?:тримач|підставк|кріплення)'),
    'strap': RegExp('$_start(?:ремінець|ремінці)'),
    'part': RegExp(
        '$_start(?:шлейф|модуль|стік|кнопк|акумулятор|батарея|амбуш|змінн|'
        'сумісн|насадк|щітк|фільтр)'),
    'game': RegExp('$_start(?:гра|диск з грою)(?![а-яіїєґ])'),
  };

  static const _accessories = {
    'case', 'glass', 'charger', 'cable', 'sticker', 'holder', 'strap', 'part', //
  };

  /// Слова, що змінюють модель.
  static const _variants = {
    'pro', 'max', 'plus', 'ultra', 'mini', 'lite', 'air', 'se', 'fe', 'slim', //
    'digital', 'edge', 'neo', 'limited', 'anc', 'oled', 'lcd', 'classic',
    'magsafe', 'elite', 'access', 'bundle', 'fold', 'flip',
  };

  static const _brands = {
    'sony', 'apple', 'samsung', 'xiaomi', 'redmi', 'poco', 'logitech', //
    'microsoft', 'asus', 'acer', 'lenovo', 'hp', 'dell', 'msi', 'lg', 'philips',
    'bosch', 'motorola', 'google', 'oneplus', 'realme', 'huawei', 'honor',
    'jbl', 'marshall', 'nintendo', 'razer', 'hyperx', 'dyson', 'tefal',
    'braun', 'gorenje', 'whirlpool', 'electrolux', 'beko', 'anker', 'baseus',
    'spigen', 'tcl', 'hisense', 'kivi', 'garmin', 'amazfit',
  };

  static const _noise = {
    'bt', 'bluetooth', 'wireless', 'controller', 'gamepad', 'smartphone', //
    'with', 'and', 'the', 'of', 'ua', 'eu', 'gen', 'generation', 'type',
    '5g', '4g', 'lte', 'nfc', 'ds', 'duos', 'dual', 'sim', 'edition', 'new',
    'galaxy', 'used', 'ref', 'refurbished', 'grade', 'esim', 'noise',
    'cancelling', 'usb', 'rgb', 'gaming', 'mouse', 'headphones', 'headset', 'stereo', 'overear',
  };

  static const _platforms = {
    'ps5', 'ps4', 'ps', 'playstation', 'pc', 'windows', 'android', 'ios', //
  };

  static const _colors = {
    'black', 'white', 'red', 'blue', 'green', 'pink', 'purple', 'grey', //
    'gray', 'silver', 'gold', 'yellow', 'orange', 'brown', 'beige', 'teal',
    'ultramarine', 'titanium', 'desert', 'natural', 'midnight', 'starlight',
    'graphite', 'cosmic', 'cosmos', 'volcanic', 'cobalt', 'sterling',
    'galactic', 'nova', 'chrome', 'pearl', 'indigo', 'ice', 'camo', 'cammo',
    'camouflage', 'navy', 'mint', 'lavender', 'violet', 'rose', 'cream',
    'ivory', 'lime', 'coral', 'sage', 'mist', 'sky', 'space', 'deep', 'light',
    'dark', 'jet', 'phantom', 'techno', 'remix', 'rhythm', 'emerald', 'color',
    'smoky', 'powder', 'icon', 'lilac', 'nickel',
  };
}
