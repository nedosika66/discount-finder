import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/app_state.dart';
import '../data/monobank.dart';
import '../domain/cashback_finder.dart';
import 'format.dart';

/// Підключення monobank і пошук кешбеку у виписці.
class MonobankPage extends StatefulWidget {
  final AppState state;
  final MonobankService service;

  /// Поточний час (у тестах — фіксований).
  final DateTime Function() now;

  const MonobankPage({
    super.key,
    required this.state,
    required this.service,
    this.now = DateTime.now,
  });

  @override
  State<MonobankPage> createState() => _MonobankPageState();
}

class _MonobankPageState extends State<MonobankPage> {
  final _token = TextEditingController();
  bool? _connected;
  bool _busy = false;
  String? _progress;
  String? _error;
  String? _info;
  CashbackScan? _scan;
  final _chosen = <String>{};

  @override
  void initState() {
    super.initState();
    widget.service.isConnected.then((v) {
      if (mounted) setState(() => _connected = v);
    });
  }

  @override
  void dispose() {
    _token.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      await action();
    } on MonobankException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Не вдалося зв\'язатися з monobank: $e');
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _progress = null;
        });
      }
    }
  }

  Future<void> _connect() => _run(() async {
    final accounts = await widget.service.connect(_token.text);
    _token.clear();
    final cards = accounts.where((a) => a.hasUahCashback).toList();
    setState(() {
      _connected = true;
      _info = cards.isEmpty
          ? 'Підключено, але гривневої картки з кешбеком не знайдено.'
          : 'Підключено. Картки з кешбеком: '
                '${cards.map((a) => a.label).join(', ')}.';
    });
  });

  Future<void> _disconnect() => _run(() async {
    await widget.service.disconnect();
    setState(() {
      _connected = false;
      _scan = null;
    });
  });

  Future<void> _find() => _run(() async {
    final scan = await widget.service.scan(
      now: widget.now(),
      progress: (p) {
        if (mounted) setState(() => _progress = p);
      },
    );
    setState(() {
      _scan = scan;
      _chosen
        ..clear()
        ..addAll([
          for (final s in scan.suggestions)
            if (_status(s) != _Status.same) s.offer.id,
        ]);
    });
  });

  _Status _status(CashbackSuggestion s) {
    for (final o in widget.state.offers) {
      if (o.id != s.offer.id) continue;
      return o.value == s.offer.value && o.validUntil == s.offer.validUntil
          ? _Status.same
          : _Status.changed;
    }
    return _Status.fresh;
  }

  void _add() {
    final added = [
      for (final s in _scan!.suggestions)
        if (_chosen.contains(s.offer.id)) s.offer,
    ];
    for (final o in added) {
      widget.state.upsertOffer(o);
    }
    widget.state.setProgramEnabled('monobank', true);
    setState(() {
      _chosen.clear();
      _info = 'Додано в «Мої знижки»: ${added.length}.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final connected = _connected;
    return Scaffold(
      appBar: AppBar(title: const Text('monobank')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (connected == null)
            const Center(child: CircularProgressIndicator())
          else if (!connected)
            ..._connectForm(theme)
          else
            ..._scanView(theme),
          if (_progress != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(_progress!)),
              ],
            ),
          ],
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                _error!,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          if (_info != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_info!),
            ),
        ],
      ),
    );
  }

  List<Widget> _connectForm(ThemeData theme) => [
    Text('Підключення через особистий API', style: theme.textTheme.titleLarge),
    const SizedBox(height: 8),
    const Text(
      'monobank не повідомляє, які категорії кешбеку ви обрали. Тому '
      'програма дивиться на ваші покупки за останній місяць і вираховує, '
      'скільки кешбеку вони дали в кожному магазині й категорії.\n\n'
      '1. Відкрийте api.monobank.ua і відскануйте QR-код у застосунку.\n'
      '2. Скопіюйте токен і вставте його нижче.\n\n'
      'Токен дає лише перегляд рахунків і виписки, переказувати гроші '
      'з ним не можна. Він зберігається зашифрованим на цьому комп\'ютері '
      'і не потрапляє в експорт даних.',
    ),
    Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: () => launchUrl(Uri.parse('https://api.monobank.ua/')),
        icon: const Icon(Icons.open_in_new),
        label: const Text('Відкрити api.monobank.ua'),
      ),
    ),
    const SizedBox(height: 8),
    TextField(
      controller: _token,
      obscureText: true,
      enableSuggestions: false,
      autocorrect: false,
      decoration: const InputDecoration(
        labelText: 'Токен',
        border: OutlineInputBorder(),
      ),
      onSubmitted: (_) => _busy ? null : _connect(),
    ),
    const SizedBox(height: 12),
    Align(
      alignment: Alignment.centerLeft,
      child: FilledButton(
        onPressed: _busy ? null : _connect,
        child: const Text('Підключити'),
      ),
    ),
  ];

  List<Widget> _scanView(ThemeData theme) {
    final scan = _scan;
    return [
      Text('Кешбек з вашої виписки', style: theme.textTheme.titleLarge),
      const SizedBox(height: 8),
      const Text(
        'Аналізуємо покупки за останні 31 день. Знайдений кешбек стане '
        'знижкою до кінця місяця: категорії monobank змінюються щомісяця, '
        'тож на початку наступного пошук варто повторити.',
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 12,
        runSpacing: 8,
        children: [
          FilledButton.icon(
            onPressed: _busy ? null : _find,
            icon: const Icon(Icons.search),
            label: const Text('Знайти кешбек у виписці'),
          ),
          OutlinedButton(
            onPressed: _busy ? null : _disconnect,
            child: const Text('Відключити monobank'),
          ),
        ],
      ),
      if (scan != null) ...[
        const SizedBox(height: 16),
        if (scan.suggestions.isEmpty)
          const Text(
            'За останній місяць покупок із кешбеком у магазинах '
            'чи категоріях програми не знайдено.',
          )
        else ...[
          for (final s in scan.suggestions) _suggestionTile(s),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              onPressed: _chosen.isEmpty ? null : _add,
              child: Text('Додати вибрані (${_chosen.length})'),
            ),
          ),
        ],
        if (scan.unmatched > 0)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Ще покупок із кешбеком поза магазинами й категоріями '
              'програми: ${scan.unmatched}.',
            ),
          ),
        if (scan.truncated)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'monobank віддає не більше 500 операцій, тож '
              'найстаріші покупки могли не потрапити в аналіз.',
            ),
          ),
      ],
    ];
  }

  Widget _suggestionTile(CashbackSuggestion s) {
    final status = switch (_status(s)) {
      _Status.same => ' · вже додано',
      _Status.changed => ' · оновить наявну',
      _Status.fresh => '',
    };
    return CheckboxListTile(
      value: _chosen.contains(s.offer.id),
      onChanged: (v) => setState(
        () => v! ? _chosen.add(s.offer.id) : _chosen.remove(s.offer.id),
      ),
      title: Text(s.offer.title.replaceFirst(' (з виписки monobank)', '')),
      subtitle: Text(
        'Покупок: ${s.purchases}, кешбек ${uah(s.cashbackTotal)}'
        ' · діє до ${date(s.offer.validUntil!)}$status',
      ),
    );
  }
}

enum _Status { fresh, changed, same }
