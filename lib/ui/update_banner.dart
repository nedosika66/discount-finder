import 'package:material_ui/material_ui.dart';

import '../data/updates.dart';

/// Смуга «Доступна нова версія» над вмістом вікна.
class UpdateBanner extends StatefulWidget {
  /// Перевірка оновлення; null — не перевіряти.
  final Future<AppUpdate?> Function()? check;
  final Future<void> Function(AppUpdate) install;

  const UpdateBanner({super.key, required this.check, required this.install});

  @override
  State<UpdateBanner> createState() => _UpdateBannerState();
}

class _UpdateBannerState extends State<UpdateBanner> {
  AppUpdate? _update;
  bool _hidden = false;
  bool _installing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final check = widget.check;
    if (check == null) return;
    // Без мережі чи при збої GitHub просто нічого не показуємо.
    check().then((u) {
      if (mounted) setState(() => _update = u);
    }, onError: (_) {});
  }

  Future<void> _install() async {
    setState(() {
      _installing = true;
      _error = null;
    });
    try {
      await widget.install(_update!);
    } catch (e) {
      if (mounted) {
        setState(() {
          _installing = false;
          _error = 'Не вдалося оновити: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = _update;
    if (u == null || _hidden) return const SizedBox.shrink();
    return MaterialBanner(
      leading: const Icon(Icons.system_update_alt),
      content: Text(
        _error ??
            (_installing
                ? 'Завантажуємо версію ${u.version}… Програма перезапуститься сама.'
                : 'Доступна нова версія ${u.version}.'),
      ),
      actions: [
        TextButton(
          onPressed: _installing ? null : () => setState(() => _hidden = true),
          child: const Text('Пізніше'),
        ),
        FilledButton(
          onPressed: _installing ? null : _install,
          child: const Text('Оновити'),
        ),
      ],
    );
  }
}
