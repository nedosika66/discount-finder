import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/app_state.dart';
import '../data/price_search.dart';
import '../domain/calculator.dart';
import '../domain/catalog.dart';
import '../domain/models.dart';
import 'format.dart';

/// Пошук товару й рейтинг магазинів з урахуванням знижок.
class SearchPage extends StatefulWidget {
  final AppState state;

  /// Джерела цін магазинів. Поки порожньо — ціни вводяться вручну.
  final List<PriceSource> sources;

  const SearchPage({super.key, required this.state, this.sources = const []});

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _query = TextEditingController();
  final _manual = {for (final s in stores) s.id: TextEditingController()};
  String _category = 'electronics';
  bool _loading = false;
  List<PriceOffer> _found = [];
  Map<String, Object> _failed = {};

  late final _calc = Calculator(programs);

  Future<void> _search() async {
    final q = _query.text.trim();
    if (q.isEmpty || widget.sources.isEmpty) return;
    setState(() => _loading = true);
    final r = await PriceSearch(widget.sources).search(q);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _found = r.offers;
      _failed = r.failedStores;
    });
  }

  List<PriceOffer> get _manualPrices => [
        for (final e in _manual.entries)
          if (double.tryParse(e.value.text.trim().replaceAll(',', '.'))
              case final p? when p > 0)
            PriceOffer(
              storeId: e.key,
              productTitle: _query.text.trim().isEmpty
                  ? 'Товар'
                  : _query.text.trim(),
              price: p,
              category: _category,
            ),
      ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: widget.state,
      builder: (context, _) {
        final prices = [..._found, ..._manualPrices];
        final plans = prices.isEmpty
            ? <PurchasePlan>[]
            : _calc.rank(prices, widget.state.wallet);
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Де купити найвигідніше', style: theme.textTheme.headlineSmall),
            const SizedBox(height: 12),
            TextField(
              controller: _query,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              decoration: InputDecoration(
                hintText: 'Що шукаємо? Напр. геймпад DualSense',
                prefixIcon: const Icon(Icons.search),
                border: const OutlineInputBorder(),
                suffixIcon: _loading
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : null,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(spacing: 6, children: [
              for (final c in categories.entries)
                ChoiceChip(
                  label: Text(c.value),
                  selected: _category == c.key,
                  onSelected: (_) => setState(() => _category = c.key),
                ),
            ]),
            if (widget.sources.isEmpty) ...[
              const SizedBox(height: 12),
              Card(
                color: theme.colorScheme.secondaryContainer,
                child: const ListTile(
                  leading: Icon(Icons.info_outline),
                  title: Text('Автоматичний пошук цін ще не підключено'),
                  subtitle: Text(
                      'Поки що введіть ціни вручну — розрахунок знижок уже працює.'),
                ),
              ),
              ExpansionTile(
                title: const Text('Ціни в магазинах'),
                initiallyExpanded: true,
                children: [
                  Wrap(spacing: 12, runSpacing: 8, children: [
                    for (final s in stores)
                      SizedBox(
                        width: 160,
                        child: TextField(
                          controller: _manual[s.id],
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            labelText: s.name,
                            suffixText: '₴',
                            isDense: true,
                          ),
                        ),
                      ),
                  ]),
                  const SizedBox(height: 12),
                ],
              ),
            ],
            if (_failed.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Не вдалося отримати ціни: '
                  '${_failed.keys.map((s) => storeById(s)?.name ?? s).join(', ')}',
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            const SizedBox(height: 12),
            for (var i = 0; i < plans.length; i++)
              PlanCard(plan: plans[i], place: i + 1),
          ],
        );
      },
    );
  }
}

class PlanCard extends StatelessWidget {
  final PurchasePlan plan;
  final int place;

  const PlanCard({super.key, required this.plan, required this.place});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final store = storeById(plan.priceOffer.storeId);
    final medal = switch (place) { 1 => '🥇', 2 => '🥈', 3 => '🥉', _ => '$place.' };
    final url = plan.priceOffer.url;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text('$medal ', style: theme.textTheme.titleLarge),
            Expanded(
              child: Text(store?.name ?? plan.priceOffer.storeId,
                  style: theme.textTheme.titleLarge),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(uah(plan.effectivePrice),
                  style: theme.textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.bold)),
              if (plan.saving > 0)
                Text(
                  '${uah(plan.priceOffer.price)} → економія ${uah(plan.saving)}',
                  style: theme.textTheme.bodySmall,
                ),
            ]),
          ]),
          if (plan.steps.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (var i = 0; i < plan.steps.length; i++)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('${i + 1}) ${stepInstruction(plan.steps[i])}'),
              ),
          ] else
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('Ваші знижки тут не діють.'),
            ),
          const SizedBox(height: 8),
          Wrap(spacing: 16, children: [
            Text('На касі: ${uah(plan.payNow)}'),
            if (plan.cashback > 0) Text('Кешбек: ${uah(plan.cashback)}'),
            for (final e in plan.pointsSpent.entries)
              Text('Витрачено (${programById(e.key)?.pointsName ?? 'бали'}): '
                  '${e.value}'),
          ]),
          if (url != null)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => launchUrl(Uri.parse(url)),
                icon: const Icon(Icons.open_in_new),
                label: const Text('Відкрити в магазині'),
              ),
            ),
        ]),
      ),
    );
  }
}
