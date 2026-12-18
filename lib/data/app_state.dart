import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../domain/calculator.dart';
import '../domain/models.dart';
import 'offer_catalog.dart';

/// Стан користувача, що зберігається локально в JSON-файлі.
class AppState extends ChangeNotifier {
  final Set<String> enabledPrograms = {};
  final Map<String, int> balances = {};
  final List<Offer> offers = [];

  /// Пропозиції зі спільного каталогу (не зберігаються: беруться з файлу
  /// каталогу при кожному запуску).
  OfferCatalog catalog = OfferCatalog.empty;

  /// Пропозиції каталогу, яких у користувача немає (id).
  final Set<String> hiddenCatalogOffers = {};

  File? _file;
  Future<void>? _saving;
  bool _unsaved = false;

  Wallet get wallet => Wallet(
    enabledPrograms: enabledPrograms,
    balances: balances,
    offers: [
      ...offers,
      ...catalog.offers.where((o) => !hiddenCatalogOffers.contains(o.id)),
    ],
  );

  /// Пропозиції каталогу для програми.
  List<Offer> catalogOffersOf(String programId) => [
    for (final o in catalog.offers)
      if (o.programId == programId) o,
  ];

  void setCatalog(OfferCatalog c) {
    catalog = c;
    notifyListeners();
  }

  void setCatalogOfferAvailable(String id, bool available) {
    available ? hiddenCatalogOffers.remove(id) : hiddenCatalogOffers.add(id);
    _changed();
  }

  Future<void> load({Directory? dir}) async {
    final base = dir ?? await getApplicationSupportDirectory();
    await base.create(recursive: true);
    _file = File('${base.path}/wallet.json');
    if (!await _file!.exists()) return;
    importJson(await _file!.readAsString(), save: false);
  }

  String exportJson() => const JsonEncoder.withIndent('  ').convert({
    'version': 1,
    'enabledPrograms': enabledPrograms.toList(),
    'balances': balances,
    'offers': offers.map((o) => o.toJson()).toList(),
    'hiddenCatalogOffers': hiddenCatalogOffers.toList(),
  });

  void importJson(String text, {bool save = true}) {
    final j = jsonDecode(text) as Map<String, dynamic>;
    enabledPrograms
      ..clear()
      ..addAll((j['enabledPrograms'] as List? ?? []).cast<String>());
    balances
      ..clear()
      ..addAll(
        (j['balances'] as Map? ?? {}).map(
          (k, v) => MapEntry(k as String, (v as num).toInt()),
        ),
      );
    offers
      ..clear()
      ..addAll(
        (j['offers'] as List? ?? []).map(
          (o) => Offer.fromJson(o as Map<String, dynamic>),
        ),
      );
    hiddenCatalogOffers
      ..clear()
      ..addAll((j['hiddenCatalogOffers'] as List? ?? []).cast<String>());
    _changed(save: save);
  }

  void setProgramEnabled(String id, bool on) {
    on ? enabledPrograms.add(id) : enabledPrograms.remove(id);
    _changed();
  }

  void setBalance(String id, int value) {
    balances[id] = value;
    _changed();
  }

  void upsertOffer(Offer offer) {
    final i = offers.indexWhere((o) => o.id == offer.id);
    i >= 0 ? offers[i] = offer : offers.add(offer);
    _changed();
  }

  void removeOffer(String id) {
    offers.removeWhere((o) => o.id == id);
    _changed();
  }

  /// Знижки, термін яких закінчується протягом [days] днів.
  List<Offer> expiringSoon({int days = 7, DateTime? now}) {
    final today = now ?? DateTime.now();
    final limit = today.add(Duration(days: days));
    return offers
        .where(
          (o) =>
              o.validUntil != null &&
              !o.validUntil!.isBefore(
                DateTime(today.year, today.month, today.day),
              ) &&
              !o.validUntil!.isAfter(limit),
        )
        .toList()
      ..sort((a, b) => a.validUntil!.compareTo(b.validUntil!));
  }

  void _changed({bool save = true}) {
    notifyListeners();
    if (save) _save();
  }

  /// Завершується, коли всі зміни записано на диск.
  Future<void> get saved => _saving ?? Future.value();

  /// Записи йдуть по одному: одночасні могли б перемішатися у файлі.
  /// Зміни, зроблені під час запису, потрапляють у наступний.
  Future<void> _save() {
    final f = _file;
    if (f == null) return Future.value();
    _unsaved = true;
    return _saving ??= _writeAll(f);
  }

  Future<void> _writeAll(File file) async {
    try {
      while (_unsaved) {
        _unsaved = false;
        // Через тимчасовий файл: якщо програму закриють посеред запису,
        // попередні дані лишаться цілими.
        final tmp = File('${file.path}.tmp');
        await tmp.writeAsString(exportJson(), flush: true);
        await tmp.rename(file.path);
      }
    } finally {
      _saving = null;
    }
  }
}
