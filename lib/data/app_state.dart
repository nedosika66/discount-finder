import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../domain/calculator.dart';
import '../domain/models.dart';

/// Стан користувача, що зберігається локально в JSON-файлі.
class AppState extends ChangeNotifier {
  final Set<String> enabledPrograms = {};
  final Map<String, int> balances = {};
  final List<Offer> offers = [];

  File? _file;

  Wallet get wallet => Wallet(
        enabledPrograms: enabledPrograms,
        balances: balances,
        offers: offers,
      );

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
      });

  void importJson(String text, {bool save = true}) {
    final j = jsonDecode(text) as Map<String, dynamic>;
    enabledPrograms
      ..clear()
      ..addAll((j['enabledPrograms'] as List? ?? []).cast<String>());
    balances
      ..clear()
      ..addAll((j['balances'] as Map? ?? {})
          .map((k, v) => MapEntry(k as String, (v as num).toInt())));
    offers
      ..clear()
      ..addAll((j['offers'] as List? ?? [])
          .map((o) => Offer.fromJson(o as Map<String, dynamic>)));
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
        .where((o) =>
            o.validUntil != null &&
            !o.validUntil!.isBefore(DateTime(today.year, today.month, today.day)) &&
            !o.validUntil!.isAfter(limit))
        .toList()
      ..sort((a, b) => a.validUntil!.compareTo(b.validUntil!));
  }

  void _changed({bool save = true}) {
    notifyListeners();
    if (save) _save();
  }

  Future<void> _save() async {
    final f = _file;
    if (f == null) return;
    await f.writeAsString(exportJson());
  }
}
