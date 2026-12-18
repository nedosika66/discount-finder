import 'package:discount_finder/data/app_state.dart';
import 'package:discount_finder/data/screen_text.dart';
import 'package:discount_finder/domain/models.dart';
import 'package:discount_finder/ui/offers_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class FakeReader implements ScreenTextReader {
  List<String>? texts;
  ScreenTextException? error;
  final calls = <ScreenshotSource>[];

  FakeReader(this.texts);

  @override
  Future<List<String>?> read(ScreenshotSource source) async {
    calls.add(source);
    if (error != null) throw error!;
    return texts;
  }
}

void main() {
  final now = DateTime(2026, 12, 18);

  Future<void> open(WidgetTester tester, AppState state, FakeReader reader,
      {String source = 'Вставити з буфера обміну'}) async {
    tester.view.physicalSize = const Size(1200, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: OffersPage(state: state, screenText: reader, now: () => now),
    ));
    await tester.tap(find.text('Зі скріншота'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(source));
    await tester.pumpAndSettle();
  }

  testWidgets('скріншот → заповнене вікно знижки → збережено',
      (tester) async {
    final state = AppState()..setProgramEnabled('uz', true);
    final reader = FakeReader([
      'Залізні друзі\n200 ₴ знижки в Comfy\nза 1500 обіймашок\n'
          'при замовленні від 2 000 ₴\nкод COMFY-UZ200 діє до 28.02.2027',
    ]);
    await open(tester, state, reader, source: 'Вибрати файл зображення');

    expect(reader.calls, [ScreenshotSource.file]);
    expect(find.text('Нова знижка зі скріншота'), findsOneWidget);
    expect(find.textContaining('Перевірте поля'), findsOneWidget);
    expect(find.text('Видалити'), findsNothing);
    expect(find.widgetWithText(TextFormField, 'COMFY-UZ200'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, '200'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, '2000'), findsOneWidget);

    await tester.tap(find.text('Зберегти'));
    await tester.pumpAndSettle();
    final o = state.offers.single;
    expect(o.programId, 'uz');
    expect(o.type, BenefitType.fixedOff);
    expect(o.value, 200);
    expect(o.minOrder, 2000);
    expect(o.pointsCost, 1500);
    expect(o.storeIds, {'comfy'});
    expect(o.code, 'COMFY-UZ200');
    expect(o.validUntil, DateTime(2027, 2, 28));
  });

  testWidgets('програму не впізнано — береться перша увімкнена',
      (tester) async {
    final state = AppState()..setProgramEnabled('fishka', true);
    await open(tester, state, FakeReader(['Знижка 15% у Фокстрот до 31.12']));
    await tester.tap(find.text('Зберегти'));
    await tester.pumpAndSettle();
    final o = state.offers.single;
    expect(o.programId, 'fishka');
    expect(o.type, BenefitType.percentOff);
    expect(o.value, 15);
    expect(o.storeIds, {'foxtrot'});
  });

  testWidgets('Ctrl+V одразу бере скріншот із буфера обміну',
      (tester) async {
    final state = AppState()..setProgramEnabled('fishka', true);
    final reader = FakeReader(['Знижка 15% у Фокстрот']);
    await tester.pumpWidget(MaterialApp(
      home: OffersPage(state: state, screenText: reader, now: () => now),
    ));
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(reader.calls, [ScreenshotSource.clipboard]);
    expect(find.text('Нова знижка зі скріншота'), findsOneWidget);
  });

  testWidgets('порожній буфер, чужий текст і помилка — повідомлення',
      (tester) async {
    final state = AppState();
    final reader = FakeReader(null);
    await open(tester, state, reader);
    expect(find.text('У буфері обміну немає зображення.'), findsOneWidget);

    reader.texts = ['Привіт'];
    await tester.tap(find.text('Зі скріншота'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Вставити з буфера обміну'));
    await tester.pumpAndSettle();
    expect(find.text('На зображенні не знайшлося тексту пропозиції.'),
        findsOneWidget);

    reader.error = const ScreenTextException('Збій');
    await tester.tap(find.text('Зі скріншота'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Вставити з буфера обміну'));
    await tester.pumpAndSettle();
    expect(find.text('Збій'), findsOneWidget);
    expect(state.offers, isEmpty);
  });
}
