import 'dart:convert';

import 'package:http/http.dart' as http;

import '../domain/catalog.dart';

/// Новина IT Club, у якій згадано наші магазини.
class ClubPost {
  final DateTime modified;
  final String title;
  final String link;
  final List<String> storeIds;
  final String text;

  const ClubPost({
    required this.modified,
    required this.title,
    required this.link,
    required this.storeIds,
    required this.text,
  });
}

/// Відкрита стрічка новин IT Club (WordPress REST API, robots.txt дозволяє).
/// Пропозиції для учасників там з'являються як дописи; з них поповнюємо
/// каталог після перевірки людиною.
class ItClubFeed {
  final http.Client client;
  static final base = Uri.parse(
    'https://itclubloyalty.com/wp-json/wp/v2/posts',
  );

  ItClubFeed(this.client);

  /// Дописи, змінені після [since], що згадують магазини з каталогу.
  Future<List<ClubPost>> postsAbout({required DateTime since}) async {
    final r = await client.get(
      base.replace(
        queryParameters: {
          'per_page': '50',
          'modified_after': since.toUtc().toIso8601String(),
          '_fields': 'modified,link,title,content',
        },
      ),
      headers: {'User-Agent': 'DiscountFinder/1.0'},
    );
    if (r.statusCode != 200) {
      throw http.ClientException('IT Club: HTTP ${r.statusCode}', base);
    }
    return parse(utf8.decode(r.bodyBytes));
  }

  static List<ClubPost> parse(String body) {
    final out = <ClubPost>[];
    for (final p in jsonDecode(body) as List) {
      final title = _plain((p['title'] as Map)['rendered'] as String);
      final text = _plain((p['content'] as Map)['rendered'] as String);
      final ids = storesInText('$title $text');
      if (ids.isEmpty) continue;
      out.add(
        ClubPost(
          modified: DateTime.parse(p['modified'] as String),
          title: title,
          link: p['link'] as String,
          storeIds: ids,
          text: text,
        ),
      );
    }
    return out;
  }

  static String _plain(String html) => html
      .replaceAll(RegExp(r'<[^>]+>'), ' ')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&#8211;', '–')
      .replaceAll('&#8217;', '’')
      .replaceAll('&amp;', '&')
      .replaceAllMapped(
        RegExp(r'&#(\d+);'),
        (m) => String.fromCharCode(int.parse(m[1]!)),
      )
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}
