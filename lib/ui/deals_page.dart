import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../domain/catalog.dart';
import '../domain/models.dart';
import 'format.dart';

/// Усі знижки, доступні користувачу: з каталогу (для увімкнених програм)
/// і додані вручну. Пошук «де в мене знижка в Сільпо?» і чи вистачає балів.
class DealsPage extends StatefulWidget {
  final AppState state;

  /// Поточний час (у тестах — фіксований).
  final DateTime Function() now;

  const DealsPage({super.key, required this.state, this.now = DateTime.now});

  @override
  State<DealsPage> createState() => _DealsPageState();
}

class _DealsPageState extends State<DealsPage> {
  String _query = '';
  bool _affordableOnly = false;

  AppState get state => widget.state;

  /// Скільки балів бракує на пропозицію (0 — вистачає).
  int _missing(Offer o) {
    if (o.pointsCost == 0) return 0;
    final have = state.balances[o.programId] ?? 0;
    return o.pointsCost > have ? o.pointsCost - have : 0;
  }

  bool _matches(Offer o, String q) {
    if (q.isEmpty) return true;
    final program = programById(o.programId)?.name ?? '';
    final where = o.storeIds.map((s) => storeById(s)?.name ?? s).join(' ');
    final hay = [
      o.title,
      o.merchant ?? '',
      o.group ?? '',
      o.city ?? '',
      o.note ?? '',
      program,
      where,
    ].join(' ').toLowerCase();
    return q.toLowerCase().split(RegExp(r'\s+')).every(hay.contains);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final today = widget.now();
        final all = [
          for (final o in state.wallet.offers)
            if (state.enabledPrograms.contains(o.programId) &&
                o.isValidOn(today) &&
                _matches(o, _query.trim()) &&
                (!_affordableOnly || _missing(o) == 0))
              o,
        ];
        final groups = <String, List<Offer>>{};
        for (final o in all) {
          groups.putIfAbsent(_groupOf(o), () => []).add(o);
        }
        final theme = Theme.of(context);
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Пропозиції', style: theme.textTheme.headlineSmall),
            const SizedBox(height: 4),
            const Text(
              'Усі знижки ваших програм: де діють, на що й скільки коштують '
              'у балах.',
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('deals-search'),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Магазин, заклад або що купуєте: Сільпо, пальне, кава…',
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
            const SizedBox(height: 8),
            FilterChip(
              label: const Text('Лише ті, на які вистачає балів'),
              selected: _affordableOnly,
              onSelected: (v) => setState(() => _affordableOnly = v),
            ),
            if (state.enabledPrograms.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 24),
                child: Text(
                  'Увімкніть свої програми в «Моїх програмах» — тут з’являться '
                  'їхні пропозиції.',
                ),
              )
            else if (all.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 24),
                child: Text('Нічого не знайдено.'),
              ),
            for (final g in groups.entries) ...[
              const SizedBox(height: 16),
              Text(
                '${g.key} (${g.value.length})',
                style: theme.textTheme.titleMedium,
              ),
              for (final o in g.value) _DealTile(offer: o, missing: _missing(o)),
            ],
          ],
        );
      },
    );
  }

  static String _groupOf(Offer o) {
    if (o.group != null) return o.group!;
    if (o.categories.length == 1) {
      return categories[o.categories.first] ?? 'Інше';
    }
    return o.storeIds.isNotEmpty ? 'Техніка та електроніка' : 'Інше';
  }
}

class _DealTile extends StatelessWidget {
  final Offer offer;
  final int missing;

  const _DealTile({required this.offer, required this.missing});

  @override
  Widget build(BuildContext context) {
    final o = offer;
    final theme = Theme.of(context);
    final program = programById(o.programId);
    final where = o.merchant ??
        (o.storeIds.isEmpty
            ? null
            : o.storeIds.map((s) => storeById(s)?.name ?? s).join(', '));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              where == null ? o.title : '$where — ${o.title}',
              style: theme.textTheme.titleSmall,
            ),
            Text(
              [
                program?.name ?? o.programId,
                if (o.pointsCost > 0)
                  '${o.pointsCost} ${program?.pointsName ?? 'балів'}',
                if (o.city != null) o.city!,
                if (o.validUntil != null) 'до ${date(o.validUntil!)}',
              ].join(' · '),
              style: theme.textTheme.bodySmall,
            ),
            if (missing > 0)
              Text(
                'Бракує $missing ${program?.pointsName ?? 'балів'}',
                style: TextStyle(color: theme.colorScheme.error),
              ),
            if (o.note != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(o.note!, style: theme.textTheme.bodySmall),
              ),
          ],
        ),
      ),
    );
  }
}
