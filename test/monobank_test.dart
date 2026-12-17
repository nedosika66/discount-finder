import 'dart:convert';

import 'package:discount_finder/data/app_state.dart';
import 'package:discount_finder/data/monobank.dart';
import 'package:discount_finder/ui/monobank_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

class MemoryTokens implements TokenStore {
  String? token;

  @override
  Future<String?> read() async => token;

  @override
  Future<void> write(String t) async => token = t;

  @override
  Future<void> delete() async => token = null;
}

const clientInfo = {
  'clientId': 'x',
  'name': 'Тест',
  'accounts': [
    {
      'id': 'black',
      'type': 'black',
      'currencyCode': 980,
      'cashbackType': 'UAH',
      'maskedPan': ['537541******1234'],
    },
    {
      'id': 'usd',
      'type': 'black',
      'currencyCode': 840,
      'cashbackType': 'None',
      'maskedPan': ['537541******9999'],
    },
    {
      'id': 'white',
      'type': 'white',
      'currencyCode': 980,
      'cashbackType': 'UAH',
      'maskedPan': ['444111******5678'],
    },
  ],
};

List<Map<String, Object>> statementOf(String account) => [
      if (account == 'black')
        {
          'id': '1',
          'time': 1797500000,
          'description': 'Rozetka',
          'mcc': 5399,
          'hold': false,
          'amount': -100000,
          'cashbackAmount': 5000,
        },
      if (account == 'white')
        {
          'id': '2',
          'time': 1797500000,
          'description': 'Сільпо',
          'mcc': 5411,
          'hold': false,
          'amount': -20000,
          'cashbackAmount': 600,
        },
    ];

({MockClient client, List<http.Request> requests}) fakeMonobank(
    {int status = 200}) {
  final requests = <http.Request>[];
  final client = MockClient((r) async {
    requests.add(r);
    if (status != 200) return http.Response('{}', status);
    final path = r.url.pathSegments;
    final body = path.last == 'client-info'
        ? clientInfo
        : statementOf(path[2]);
    return http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
  });
  return (client: client, requests: requests);
}

void main() {
  final now = DateTime(2026, 12, 18, 12);

  test('токен перевіряється й зберігається, виписка — по кожній картці',
      () async {
    final api = fakeMonobank();
    final tokens = MemoryTokens();
    final waits = <Duration>[];
    final service = MonobankService(
      tokens: tokens,
      client: api.client,
      wait: (d) async => waits.add(d),
    );

    final accounts = await service.connect('  secret-token \n');
    expect(tokens.token, 'secret-token');
    expect(accounts.where((a) => a.hasUahCashback).map((a) => a.label),
        ['black 1234', 'white 5678']);

    final progress = <String>[];
    final scan = await service.scan(now: now, progress: progress.add);

    // client-info запитується один раз: результат connect запам'ятовано.
    expect(api.requests.map((r) => r.url.pathSegments.take(3).join('/')), [
      'personal/client-info',
      'personal/statement/black',
      'personal/statement/white',
    ]);
    expect(api.requests.every((r) => r.headers['X-Token'] == 'secret-token'),
        isTrue);
    final seg = api.requests[1].url.pathSegments;
    final from = int.parse(seg[3]), to = int.parse(seg[4]);
    expect(to, now.millisecondsSinceEpoch ~/ 1000);
    expect(to - from, lessThanOrEqualTo(2682000));
    expect(to - from, greaterThan(2600000));

    expect(waits, [const Duration(seconds: 61)]);
    expect(progress.any((p) => p.contains('раз на хвилину')), isTrue);
    expect(scan.suggestions.map((s) => (s.offer.id, s.offer.value)), [
      ('monobank-auto-store-rozetka', 5.0),
      ('monobank-auto-cat-food', 3.0),
    ]);
    expect(scan.truncated, isFalse);

    await service.disconnect();
    expect(tokens.token, isNull);
    expect(await service.isConnected, isFalse);
  });

  test('невірний токен не зберігається', () async {
    final tokens = MemoryTokens();
    final service = MonobankService(
        tokens: tokens, client: fakeMonobank(status: 403).client);
    await expectLater(
      service.connect('bad'),
      throwsA(isA<MonobankException>()
          .having((e) => e.message, 'message', contains('не прийняв токен'))),
    );
    expect(tokens.token, isNull);
  });

  test('обмеження частоти — зрозуміле повідомлення', () async {
    final tokens = MemoryTokens()..token = 't';
    final service = MonobankService(
        tokens: tokens, client: fakeMonobank(status: 429).client);
    await expectLater(
      service.scan(now: now),
      throwsA(isA<MonobankException>()
          .having((e) => e.message, 'message', contains('раз на хвилину'))),
    );
  });

  testWidgets('екран: підключити, знайти кешбек, додати в знижки',
      (tester) async {
    tester.view.physicalSize = const Size(1000, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final state = AppState();
    final tokens = MemoryTokens();
    final service = MonobankService(
      tokens: tokens,
      client: fakeMonobank().client,
      wait: (_) async {},
    );
    await tester.pumpWidget(MaterialApp(
      home: MonobankPage(state: state, service: service, now: () => now),
    ));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'secret-token');
    await tester.tap(find.text('Підключити'));
    await tester.pumpAndSettle();
    expect(tokens.token, 'secret-token');
    expect(find.textContaining('black 1234, white 5678'), findsOneWidget);

    await tester.tap(find.text('Знайти кешбек у виписці'));
    await tester.pumpAndSettle();
    expect(find.text('Кешбек 5% у Rozetka'), findsOneWidget);
    expect(find.text('Кешбек 3% — Їжа та напої'), findsOneWidget);

    // Знімаємо галочку з їжі й додаємо решту.
    await tester.tap(find.text('Кешбек 3% — Їжа та напої'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Додати вибрані (1)'));
    await tester.pumpAndSettle();
    expect(state.offers.map((o) => o.id), ['monobank-auto-store-rozetka']);
    expect(state.enabledPrograms, contains('monobank'));
    expect(find.textContaining('вже додано'), findsOneWidget);

    await tester.tap(find.text('Відключити monobank'));
    await tester.pumpAndSettle();
    expect(tokens.token, isNull);
    expect(find.text('Підключити'), findsOneWidget);
  });
}
