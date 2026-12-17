import 'package:discount_finder/domain/models.dart';
import 'package:discount_finder/domain/product_matcher.dart';
import 'package:flutter_test/flutter_test.dart';

bool same(String a, String b) => ProductKey(a).isSameProduct(ProductKey(b));
bool found(String query, String title) =>
    ProductKey(query).isFoundIn(ProductKey(title));

void main() {
  group('однаковий товар', () {
    for (final (a, b) in [
      (
        'Бездротовий геймпад DualSense для PS5 White (1000050246)',
        'Геймпад SONY PlayStation 5 Dualsense Black (9827696)',
      ),
      (
        'Геймпад DualSense Wireless Controller для PS5 White',
        'Бездротовий контролер DualSense (PS5) DualSense (PS5)',
      ),
      (
        'Бездротовий геймпад Sony PlayStation Dualsense White для PS5/PS5 Pro/PS5 Digital Edition',
        'Геймпад SONY PlayStation 5 Dualsense Black (9827696)',
      ),
      (
        'Смартфон Apple iPhone 16 128Gb Black',
        'Смартфон Apple iPhone 16 128 ГБ Pink (MYEA3SX/A)',
      ),
      (
        'Смартфон Samsung Galaxy S25 12/256GB Navy',
        'Samsung S25 256 GB Silver',
      ),
      (
        'Навушники Sony WH-1000XM5 Powder Pink (WH1000XM5P.CE7)',
        'Навушники Bluetooth 5.2 Sony WH-1000XM5 Silver',
      ),
      (
        'Навушники Sony WH-1000XM5 (Midnight Blue) WH1000XM5L.CE7',
        'Навушники Sony WH-1000XM5 Black',
      ),
      ('Навушники Sony WH-1000XM5 Black', 'Гарнітура SONY WH1000XM5 Silver'),
    ]) {
      test('$a = $b', () => expect(same(a, b), isTrue));
    }
  });

  group('різні товари', () {
    for (final (a, b) in [
      ('Смартфон Apple iPhone 16 128GB', 'Смартфон Apple iPhone 16 256GB'),
      ('Смартфон Apple iPhone 16 128GB', 'Смартфон Apple iPhone 16 Pro 128GB'),
      ('Смартфон Apple iPhone 16 128GB', 'Смартфон Apple iPhone 15 128GB'),
      (
        'Смартфон Apple iPhone 16 128GB Black',
        'Б/В Apple iPhone 16 128Gb Black (Це Ідеал)',
      ),
      ('Геймпад Sony DualSense', 'Геймпад Sony DualSense Edge'),
      ('Геймпад Sony DualSense', 'Зарядна станція Sony DualSense'),
      (
        'Геймпад Sony DualSense',
        'Ігрова консоль Sony PlayStation 5 Slim + DualSense',
      ),
      ('Геймпад Sony DualSense', 'Геймпад DualSense God of War'),
      ('Навушники Sony WH-1000XM5', 'Навушники Sony WH-1000XM4'),
      (
        'Пилосос Dyson V15',
        'Меблева насадка сумісна з моделями пилососів Dyson V15',
      ),
      ('Чохол Spigen для iPhone 16', 'Чохол Spigen для iPhone 15'),
      ('Смартфон Xiaomi 14 8/256GB', 'Смартфон Xiaomi 14 12/256GB'),
      (
        'Навушники Sony WH-1000XM5 Black (WH1000XM5B.CE7)',
        "Амбушюрі SONY для навушників Sony WH-1000XM5 з ефектом пам'яті чорні",
      ),
      ('Навушники Sony WH-1000XM5', 'Амбушюри для Sony WH-1000XM5 (2703086538)'),
      ('Навушники Sony WH-1000XM5', 'Щось нове для Sony WH-1000XM5'),
      ('Apple iPhone 16 128GB Black (MYE73)', 'iPhone 16 128GB Black (У1)'),
      (
        'Бездротовий геймпад DualSense для PS5 White',
        'Бездротовий геймпад DualSense для PS5 Icon Blue Limited Edition (1000053187)',
      ),
    ]) {
      test('$a ≠ $b', () => expect(same(a, b), isFalse));
    }
  });

  test('відповідність запиту', () {
    expect(found('dualsense', 'Геймпад Sony DualSense'), isTrue);
    expect(found('iphone 16 128', 'Смартфон Apple iPhone 16 128GB'), isTrue);
    expect(found('iphone 16', 'Смартфон Apple iPhone 15 128GB'), isFalse);
    expect(found('1000xm5', 'Навушники Sony WH-1000XM5'), isTrue);
    expect(found('геймпад dualsense', 'Контролер DualSense'), isTrue);
    expect(found('геймпад dualsense', 'Зарядна станція DualSense'), isFalse);
    expect(found('чохол iphone 16', 'Смартфон Apple iPhone 16'), isFalse);
    expect(found('чохол iphone 16', 'Чохол Spigen для iPhone 16'), isTrue);
    expect(found('sony dualsense', 'Геймпад DualSense для PS5'), isTrue);
  });

  test('назва групи без кольору й зайвих пробілів', () {
    String t(String s) => ProductKey.withoutColorAndCode(s);
    expect(t('Геймпад Dualsense BT (Icon Blue Limited Edition) (1000053187)'),
        'Геймпад Dualsense BT (Limited Edition)');
    expect(t('Навушники Sony [Limited Black]'), 'Навушники Sony [Limited]');
    expect(t('Геймпад DualSense (Midnight Black)'), 'Геймпад DualSense');
  });

  test('групи: більше магазинів — вище, зайве відкинуто', () {
    PriceOffer o(String store, String title, double price) => PriceOffer(
        storeId: store, productTitle: title, price: price, category: 'x');
    final groups = groupOffers('dualsense', [
      o('rozetka', 'Зарядна станція для DualSense', 900),
      o('allo', 'Зарядна станція для DualSense', 900),
      o('citrus', 'Зарядна станція для DualSense', 900),
      o('rozetka', 'Геймпад Sony DualSense White', 2799),
      o('rozetka', 'Геймпад Xbox Series', 2500),
      o('moyo', 'Геймпад DualSense для PS5 Black (1000040731)', 2699),
    ]);
    expect(groups.length, 2);
    expect(groups.first.storeCount, 2);
    expect(groups.first.minPrice, 2699);
    expect(groups.first.title, 'Геймпад Sony DualSense');
  });
}
