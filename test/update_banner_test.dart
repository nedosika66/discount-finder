import 'package:discount_finder/data/updates.dart';
import 'package:discount_finder/ui/update_banner.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final update = AppUpdate('1.1.0', Uri.parse('https://x/setup.exe'), '');

  Future<void> show(WidgetTester tester, UpdateBanner banner) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: banner)));
    await tester.pumpAndSettle();
  }

  testWidgets('нова версія — смуга з кнопкою «Оновити»', (tester) async {
    AppUpdate? installed;
    await show(
      tester,
      UpdateBanner(
        check: () async => update,
        install: (u) async => installed = u,
      ),
    );
    expect(find.text('Доступна нова версія 1.1.0.'), findsOneWidget);
    await tester.tap(find.text('Оновити'));
    await tester.pump();
    expect(installed, update);
    expect(find.textContaining('Завантажуємо версію 1.1.0'), findsOneWidget);
  });

  testWidgets('«Пізніше» ховає смугу', (tester) async {
    await show(
      tester,
      UpdateBanner(check: () async => update, install: (_) async {}),
    );
    await tester.tap(find.text('Пізніше'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Доступна нова версія'), findsNothing);
  });

  testWidgets('немає оновлення, перевірка вимкнена чи збій — нічого', (
    tester,
  ) async {
    for (final check in <Future<AppUpdate?> Function()?>[
      () async => null,
      null,
      () async => throw Exception('офлайн'),
    ]) {
      await show(tester, UpdateBanner(check: check, install: (_) async {}));
      expect(find.byType(MaterialBanner), findsNothing);
    }
  });

  testWidgets('помилка встановлення — повідомлення', (tester) async {
    await show(
      tester,
      UpdateBanner(
        check: () async => update,
        install: (_) async => throw Exception('немає мережі'),
      ),
    );
    await tester.tap(find.text('Оновити'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Не вдалося оновити'), findsOneWidget);
    expect(find.text('Оновити'), findsOneWidget);
  });
}
