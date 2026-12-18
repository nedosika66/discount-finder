// Щотижнева перевірка: нові дописи IT Club про наші магазини.
// Друкує Markdown для задачі «поповнити каталог»; код виходу 2 — є що
// переглянути, 0 — нічого нового.
// ignore_for_file: avoid_print
import 'dart:io';

import 'package:discount_finder/data/itclub_feed.dart';
import 'package:discount_finder/domain/catalog.dart';
import 'package:http/http.dart' as http;

Future<void> main(List<String> args) async {
  final days = args.isEmpty ? 8 : int.parse(args.first);
  final client = http.Client();
  try {
    final posts = await ItClubFeed(client)
        .postsAbout(since: DateTime.now().subtract(Duration(days: days)));
    if (posts.isEmpty) {
      print('Нових дописів IT Club про наші магазини за $days дн. немає.');
      exit(0);
    }
    print(
      'Нові дописи IT Club про наші магазини. Якщо це знижка для '
      'учасників — додайте її в `catalog/offers.json` (з `source` і '
      '`checked`).\n',
    );
    for (final p in posts) {
      final names = p.storeIds
          .map((id) => storeById(id)?.name ?? id)
          .join(', ');
      final short = p.text.length > 500
          ? '${p.text.substring(0, 500)}…'
          : p.text;
      print(
        '### [${p.title}](${p.link})\n'
        '${p.modified.toIso8601String().substring(0, 10)} · $names\n\n'
        '> $short\n',
      );
    }
    exit(2);
  } finally {
    client.close();
  }
}
