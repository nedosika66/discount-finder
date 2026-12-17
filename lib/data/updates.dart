import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// Версія цієї збірки: CI передає `--dart-define=APP_VERSION=1.2.3`
/// (з `version:` у pubspec.yaml).
const appVersion = String.fromEnvironment('APP_VERSION', defaultValue: '0.0.0');

/// Публічний репозиторій GitHub із релізами (`власник/назва`). Порожньо —
/// перевірка оновлень вимкнена. CI передає `--dart-define=RELEASES_REPO=…`.
const releasesRepo = String.fromEnvironment('RELEASES_REPO');

/// Нова версія, яку можна встановити.
class AppUpdate {
  final String version;
  final Uri installer;
  final String notes;

  const AppUpdate(this.version, this.installer, this.notes);
}

/// 1.10.0 > 1.9.3; суфікси на кшталт «-beta» ігноруються.
int compareVersions(String a, String b) {
  List<int> parts(String v) => [
    for (final p
        in v
            .replaceFirst(RegExp(r'^v'), '')
            .split(RegExp(r'[-+]'))
            .first
            .split('.'))
      int.tryParse(p) ?? 0,
  ];
  final x = parts(a), y = parts(b);
  for (var i = 0; i < 3; i++) {
    final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
    if (d != 0) return d.sign;
  }
  return 0;
}

/// Перевіряє останній реліз на GitHub і, якщо він новіший, повертає його
/// інсталятор (файл `*Setup*.exe` серед завантажень релізу).
class UpdateChecker {
  final http.Client client;
  final String repo;
  final String current;

  const UpdateChecker(
    this.client, {
    this.repo = releasesRepo,
    this.current = appVersion,
  });

  bool get enabled => repo.isNotEmpty;

  Future<AppUpdate?> check() async {
    if (!enabled) return null;
    final r = await client.get(
      Uri.https('api.github.com', '/repos/$repo/releases/latest'),
      headers: const {
        'Accept': 'application/vnd.github+json',
        'User-Agent': 'DiscountFinder/1.0',
      },
    );
    if (r.statusCode != 200) return null;
    return parseRelease(utf8.decode(r.bodyBytes), current);
  }

  static AppUpdate? parseRelease(String body, String current) {
    final j = jsonDecode(body) as Map<String, dynamic>;
    if (j['draft'] == true || j['prerelease'] == true) return null;
    final version = (j['tag_name'] as String? ?? '').replaceFirst('v', '');
    if (version.isEmpty || compareVersions(version, current) <= 0) return null;
    for (final a in (j['assets'] as List? ?? []).cast<Map<String, dynamic>>()) {
      final name = a['name'] as String? ?? '';
      if (RegExp(r'setup.*\.exe$', caseSensitive: false).hasMatch(name)) {
        return AppUpdate(
          version,
          Uri.parse(a['browser_download_url'] as String),
          j['body'] as String? ?? '',
        );
      }
    }
    return null;
  }

  /// Завантажує інсталятор у тимчасову папку й запускає його. Інсталятор
  /// сам закриє програму, оновить її й запустить знову.
  Future<void> install(AppUpdate update) async {
    final r = await client.get(update.installer);
    if (r.statusCode != 200) {
      throw HttpException('Не вдалося завантажити оновлення (${r.statusCode})');
    }
    final dir = await Directory.systemTemp.createTemp('vyhidna-update');
    final file = File(
      '${dir.path}${Platform.pathSeparator}'
      'VyhidnaPokupka-Setup-${update.version}.exe',
    );
    await file.writeAsBytes(r.bodyBytes, flush: true);
    await Process.start(file.path, [
      '/SILENT',
      '/CLOSEAPPLICATIONS',
    ], mode: ProcessStartMode.detached);
  }
}
