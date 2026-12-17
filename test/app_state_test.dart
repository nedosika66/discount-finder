import 'dart:io';

import 'package:discount_finder/data/app_state.dart';
import 'package:discount_finder/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('дані зберігаються у файл і читаються назад', () async {
    final dir = await Directory.systemTemp.createTemp('wallet');
    final a = AppState();
    await a.load(dir: dir);
    a.setProgramEnabled('uz', true);
    a.setBalance('uz', 650);
    a.upsertOffer(Offer(
      id: 'x',
      programId: 'uz',
      title: 'ROZETKA −200 ₴',
      type: BenefitType.fixedOff,
      value: 200,
      storeIds: const {'rozetka'},
      pointsCost: 500,
      validUntil: DateTime(2026, 12, 20),
      notCombinableWith: const {Slot.referralCashback},
    ));
    await a.saved;

    final b = AppState();
    await b.load(dir: dir);
    expect(b.enabledPrograms, {'uz'});
    expect(b.balances, {'uz': 650});
    final o = b.offers.single;
    expect(o.pointsCost, 500);
    expect(o.validUntil, DateTime(2026, 12, 20));
    expect(o.notCombinableWith, {Slot.referralCashback});
    await dir.delete(recursive: true);
  });

  test('багато швидких змін: у файлі остання, тимчасового файлу немає', () async {
    final dir = await Directory.systemTemp.createTemp('wallet');
    final a = AppState();
    await a.load(dir: dir);
    for (var i = 1; i <= 200; i++) {
      a.setBalance('uz', i);
      if (i % 20 == 0) await Future<void>.delayed(Duration.zero);
    }
    await a.saved;

    final b = AppState();
    await b.load(dir: dir);
    expect(b.balances, {'uz': 200});
    expect(dir.listSync().length, 1);

    // Після паузи запис запускається знову.
    a.setBalance('uz', 7);
    await a.saved;
    await b.load(dir: dir);
    expect(b.balances, {'uz': 7});
    await dir.delete(recursive: true);
  });

  test('нагадування про знижки, що скоро закінчуються', () {
    final s = AppState();
    final now = DateTime(2026, 12, 16);
    Offer o(String id, DateTime? until) => Offer(
        id: id,
        programId: 'itclub',
        title: id,
        type: BenefitType.fixedOff,
        value: 1,
        validUntil: until);
    s.offers.addAll([
      o('later', DateTime(2027, 1, 30)),
      o('soon', DateTime(2026, 12, 20)),
      o('expired', DateTime(2026, 12, 1)),
      o('none', null),
    ]);
    expect(s.expiringSoon(now: now).map((o) => o.id), ['soon']);
  });
}
