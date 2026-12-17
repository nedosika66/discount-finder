import 'dart:convert';

import 'package:discount_finder/data/updates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

String release(
  String tag, {
  bool prerelease = false,
  String asset = 'VyhidnaPokupka-Setup-1.1.0.exe',
}) => jsonEncode({
  'tag_name': tag,
  'draft': false,
  'prerelease': prerelease,
  'body': 'Що нового',
  'assets': [
    {
      'name': 'discount-finder-windows.zip',
      'browser_download_url': 'https://x/zip',
    },
    {'name': asset, 'browser_download_url': 'https://x/setup.exe'},
  ],
});

void main() {
  test('порівняння версій', () {
    expect(compareVersions('1.10.0', '1.9.3'), 1);
    expect(compareVersions('v1.0.0', '1.0'), 0);
    expect(compareVersions('1.0.0-beta', '1.0.1'), -1);
  });

  test('новіший реліз з інсталятором — оновлення', () {
    final u = UpdateChecker.parseRelease(release('v1.1.0'), '1.0.0')!;
    expect(u.version, '1.1.0');
    expect(u.installer.toString(), 'https://x/setup.exe');
    expect(u.notes, 'Що нового');
  });

  test('та сама версія, попередній реліз чи без інсталятора — нічого', () {
    expect(UpdateChecker.parseRelease(release('v1.0.0'), '1.0.0'), isNull);
    expect(
      UpdateChecker.parseRelease(release('v2.0.0', prerelease: true), '1.0.0'),
      isNull,
    );
    expect(
      UpdateChecker.parseRelease(
        release('v2.0.0', asset: 'notes.txt'),
        '1.0.0',
      ),
      isNull,
    );
  });

  test(
    'без репозиторію релізів перевірка вимкнена й не ходить у мережу',
    () async {
      var calls = 0;
      final client = MockClient((_) async {
        calls++;
        return http.Response('', 200);
      });
      final checker = UpdateChecker(client, repo: '', current: '1.0.0');
      expect(checker.enabled, isFalse);
      expect(await checker.check(), isNull);
      expect(calls, 0);
    },
  );

  test('запит до GitHub', () async {
    Uri? asked;
    final client = MockClient((r) async {
      asked = r.url;
      return http.Response.bytes(utf8.encode(release('v1.1.0')), 200);
    });
    final u = await UpdateChecker(
      client,
      repo: 'owner/releases',
      current: '1.0.0',
    ).check();
    expect(
      asked.toString(),
      'https://api.github.com/repos/owner/releases/releases/latest',
    );
    expect(u!.version, '1.1.0');
  });
}
