import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../domain/cashback_finder.dart';

/// monobank відповів помилкою. [message] — для користувача.
class MonobankException implements Exception {
  final String message;

  const MonobankException(this.message);

  @override
  String toString() => message;
}

/// Рахунок (картка) клієнта.
class MonoAccount {
  final String id;
  final String type;
  final int currencyCode;

  /// UAH, Miles або None.
  final String cashbackType;
  final List<String> maskedPan;

  const MonoAccount({
    required this.id,
    required this.type,
    required this.currencyCode,
    required this.cashbackType,
    required this.maskedPan,
  });

  /// Гривнева картка з кешбеком у гривнях — лише її кешбек ми рахуємо.
  bool get hasUahCashback => currencyCode == 980 && cashbackType == 'UAH';

  String get label {
    final pan = maskedPan.isEmpty
        ? ''
        : ' ${maskedPan.first.substring(maskedPan.first.length - 4)}';
    return '$type$pan';
  }

  factory MonoAccount.fromJson(Map<String, dynamic> j) => MonoAccount(
    id: j['id'] as String,
    type: j['type'] as String? ?? '',
    currencyCode: j['currencyCode'] as int? ?? 0,
    cashbackType: j['cashbackType'] as String? ?? 'None',
    maskedPan: [...(j['maskedPan'] as List? ?? []).cast<String>()],
  );
}

/// Особистий API monobank: https://api.monobank.ua/docs/
///
/// Кожну функцію можна викликати не частіше ніж раз на 60 секунд.
class MonobankClient {
  static final _base = Uri.parse('https://api.monobank.ua');

  /// Найдовший період виписки, який дозволяє monobank: 31 доба + 1 година.
  static const maxPeriod = Duration(seconds: 2682000);

  final http.Client client;
  final String token;

  const MonobankClient(this.client, this.token);

  Future<List<MonoAccount>> accounts() async {
    final j = await _get('/personal/client-info') as Map<String, dynamic>;
    return [
      for (final a
          in (j['accounts'] as List? ?? []).cast<Map<String, dynamic>>())
        MonoAccount.fromJson(a),
    ];
  }

  Future<List<StatementItem>> statement(
    String accountId,
    DateTime from,
    DateTime to,
  ) async {
    int s(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;
    final j = await _get(
      '/personal/statement/$accountId/${s(from)}/${s(to)}',
    ) as List;
    return [
      for (final i in j.cast<Map<String, dynamic>>()) StatementItem.fromJson(i),
    ];
  }

  Future<Object?> _get(String path) async {
    final r = await client.get(
      _base.replace(path: path),
      headers: {'X-Token': token},
    );
    switch (r.statusCode) {
      case 200:
        return jsonDecode(utf8.decode(r.bodyBytes));
      case 401:
      case 403:
        throw const MonobankException(
          'monobank не прийняв токен. Перевірте його або створіть новий.',
        );
      case 429:
        throw const MonobankException(
          'monobank дозволяє такий запит раз на хвилину. Спробуйте трохи пізніше.',
        );
      default:
        throw MonobankException('monobank відповів помилкою ${r.statusCode}.');
    }
  }
}

/// Де лежить токен monobank. Не в wallet.json: той експортується в буфер
/// обміну, а токен відкриває доступ до виписки.
abstract class TokenStore {
  Future<String?> read();
  Future<void> write(String token);
  Future<void> delete();
}

/// Зашифроване сховище системи (у Windows — DPAPI).
class SecureTokenStore implements TokenStore {
  static const _key = 'monobank_token';
  final _storage = const FlutterSecureStorage();

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String token) => _storage.write(key: _key, value: token);

  @override
  Future<void> delete() => _storage.delete(key: _key);
}

/// Результат аналізу виписки.
class CashbackScan {
  final List<CashbackSuggestion> suggestions;

  /// Скільки покупок з кешбеком не вдалося віднести ні до магазину,
  /// ні до категорії.
  final int unmatched;

  /// Рахунки, виписку яких проаналізовано.
  final List<MonoAccount> accounts;

  /// У виписці 500 операцій — monobank віддає не більше, частину пропущено.
  final bool truncated;

  const CashbackScan({
    required this.suggestions,
    required this.unmatched,
    required this.accounts,
    required this.truncated,
  });
}

/// Токен, запити до monobank і пошук кешбеку у виписці.
class MonobankService {
  final TokenStore tokens;
  final http.Client client;

  /// Пауза між запитами виписки різних рахунків (обмеження monobank).
  final Future<void> Function(Duration) wait;

  MonobankService({
    required this.tokens,
    required this.client,
    this.wait = Future<void>.delayed,
  });

  List<MonoAccount>? _accounts;

  /// Перевіряє токен і запам'ятовує його. Кидає [MonobankException].
  Future<List<MonoAccount>> connect(String token) async {
    final accounts = await MonobankClient(client, token.trim()).accounts();
    await tokens.write(token.trim());
    return _accounts = accounts;
  }

  Future<void> disconnect() async {
    _accounts = null;
    await tokens.delete();
  }

  Future<bool> get isConnected async => (await tokens.read()) != null;

  /// Виписка за останню доступну добу всіх гривневих карток і пропозиції
  /// кешбеку з неї. [progress] отримує текст для користувача.
  Future<CashbackScan> scan({
    required DateTime now,
    void Function(String)? progress,
  }) async {
    final token = await tokens.read();
    if (token == null) {
      throw const MonobankException('Спершу підключіть monobank.');
    }
    final api = MonobankClient(client, token);
    progress?.call('Отримуємо список карток…');
    final accounts = (_accounts ??= await api.accounts())
        .where((a) => a.hasUahCashback)
        .toList();
    if (accounts.isEmpty) {
      throw const MonobankException(
        'Не знайдено гривневої картки з кешбеком у гривнях.',
      );
    }
    final from = now.subtract(
      MonobankClient.maxPeriod - const Duration(minutes: 5),
    );
    final items = <StatementItem>[];
    var truncated = false;
    for (var i = 0; i < accounts.length; i++) {
      if (i > 0) {
        progress?.call(
          'monobank дозволяє запит раз на хвилину. Чекаємо, '
          'щоб отримати виписку картки ${i + 1} з ${accounts.length}…',
        );
        await wait(const Duration(seconds: 61));
      }
      progress?.call('Отримуємо виписку картки ${accounts[i].label}…');
      final part = await api.statement(accounts[i].id, from, now);
      truncated |= part.length >= 500;
      items.addAll(part);
    }
    final found = findCashback(items, now: now);
    return CashbackScan(
      suggestions: found.suggestions,
      unmatched: found.unmatched,
      accounts: accounts,
      truncated: truncated,
    );
  }
}
