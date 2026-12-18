import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/app_state.dart';
import '../data/price_search.dart';
import '../data/store_sources.dart';
import '../domain/calculator.dart';
import '../domain/catalog.dart';
import '../domain/models.dart';
import '../domain/product_matcher.dart';
import 'format.dart';

/// Пошук товару й рейтинг магазинів з урахуванням знижок.
///
/// Спершу показує знайдені товари, після вибору — магазини, де він є.
class SearchPage extends StatefulWidget {
  final AppState state;
  final List<PriceSource> sources;

  const SearchPage({super.key, required this.state, this.sources = const []});

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  static const _pageSize = 20;

  final _query = TextEditingController();
  final _manual = {for (final s in stores) s.id: TextEditingController()};
  String _category = 'electronics';
  bool _loading = false;

  /// Запит, за яким показано результати. Null — ще не шукали.
  String? _searched;
  int _searchId = 0;
  List<ProductGroup> _groups = [];
  ProductGroup? _selected;
  int _shown = _pageSize;
  Map<String, Object> _failed = {};

  late final _calc = Calculator(programs);

  late final _manualStores = [
    for (final s in stores)
      if (!widget.sources.any((x) => x.storeId == s.id)) s,
  ];

  @override
  void dispose() {
    _query.dispose();
    for (final c in _manual.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _search() async {
    final q = _query.text.trim();
    if (q.isEmpty || widget.sources.isEmpty) return;
    final id = ++_searchId;
    setState(() {
      _loading = true;
      _groups = [];
      _selected = null;
      _shown = _pageSize;
      _failed = {};
      // Введені вручну ціни стосувалися попереднього товару.
      if (_searched != null && _searched != q) _clearManual();
      _searched = q;
    });
    final r = await PriceSearch(widget.sources).search(q);
    if (!mounted || id != _searchId) return;
    setState(() {
      _loading = false;
      _groups = groupOffers(q, r.offers);
      _failed = r.failedStores;
    });
  }

  void _clearManual() {
    for (final c in _manual.values) {
      c.clear();
    }
  }

  void _select(ProductGroup? group) => setState(() {
    _selected = group;
    _clearManual();
  });

  List<PriceOffer> get _manualPrices => [
    for (final e in _manual.entries)
      if (parsePrice(e.value.text) case final p?)
        PriceOffer(
          storeId: e.key,
          productTitle:
              _selected?.title ??
              (_query.text.trim().isEmpty ? 'Товар' : _query.text.trim()),
          price: p,
          category: _category,
        ),
  ];

  /// Найвигідніший план у кожному магазині. Ціна, введена вручну, замінює
  /// знайдену в тому ж магазині.
  List<PurchasePlan> _plans(List<PriceOffer> found) {
    final manual = _manualPrices;
    final manualStores = {for (final p in manual) p.storeId};
    final seen = <String>{};
    return _calc
        .rank([
          for (final p in found)
            if (!manualStores.contains(p.storeId)) p.withCategory(_category),
          ...manual,
        ], widget.state.wallet)
        .where((p) => seen.add(p.priceOffer.storeId))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: widget.state,
      builder: (context, _) {
        final selected = _selected;
        final plans = _plans(selected?.offers ?? const []);
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'Де купити найвигідніше',
              style: theme.textTheme.headlineSmall,
            ),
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
                    : IconButton(
                        tooltip: 'Шукати',
                        onPressed: _search,
                        icon: const Icon(Icons.arrow_forward),
                      ),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              children: [
                for (final c in categories.entries)
                  ChoiceChip(
                    label: Text(c.value),
                    selected: _category == c.key,
                    onSelected: (_) => setState(() => _category = c.key),
                  ),
              ],
            ),
            if (_failed.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Не вдалося отримати ціни: '
                  '${_failed.keys.map((s) => storeById(s)?.name ?? s).join(', ')}',
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            if (selected != null) ...[
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => _select(null),
                  icon: const Icon(Icons.arrow_back),
                  label: const Text('До списку товарів'),
                ),
              ),
              Text(selected.title, style: theme.textTheme.titleLarge),
            ],
            _manualEntry(),
            const SizedBox(height: 12),
            for (var i = 0; i < plans.length; i++)
              PlanCard(plan: plans[i], place: i + 1),
            if (selected == null && plans.isEmpty) ..._results(theme),
          ],
        );
      },
    );
  }

  Widget _manualEntry() => ExpansionTile(
    title: const Text('Ввести ціни вручну'),
    subtitle: widget.sources.isEmpty || _manualStores.isEmpty
        ? null
        : Text(
            'Не шукаємо автоматично: '
            '${_manualStores.map((s) => s.name).join(', ')}',
          ),
    initiallyExpanded: widget.sources.isEmpty,
    children: [
      Wrap(
        spacing: 12,
        runSpacing: 8,
        children: [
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
        ],
      ),
      const SizedBox(height: 12),
    ],
  );

  List<Widget> _results(ThemeData theme) {
    if (_searched == null || _loading) return const [];
    if (_groups.isEmpty) {
      return [
        Text(
          'За запитом «$_searched» нічого не знайдено. '
          'Спробуйте коротший запит, напр. лише модель.',
        ),
      ];
    }
    return [
      Text('Оберіть товар', style: theme.textTheme.titleMedium),
      const SizedBox(height: 8),
      for (final g in _groups.take(_shown)) _groupTile(g),
      if (_groups.length > _shown)
        TextButton(
          onPressed: () => setState(() => _shown += _pageSize),
          child: Text('Показати ще (${_groups.length - _shown})'),
        ),
    ];
  }

  Widget _groupTile(ProductGroup g) {
    final best = _plans(g.offers).first;
    final names = {
      for (final o in g.offers) storeById(o.storeId)?.name ?? o.storeId,
    };
    return Card(
      child: ListTile(
        title: Text(g.title),
        subtitle: Text(names.join(', ')),
        trailing: Text(
          'від ${uah(best.effectivePrice)}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        onTap: () => _select(g),
      ),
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
    final medal = switch (place) {
      1 => '🥇',
      2 => '🥈',
      3 => '🥉',
      _ => '$place.',
    };
    final url = plan.priceOffer.url;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('$medal ', style: theme.textTheme.titleLarge),
                Expanded(
                  child: Text(
                    store?.name ?? plan.priceOffer.storeId,
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      uah(plan.effectivePrice),
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (plan.saving > 0)
                      Text(
                        '${uah(plan.priceOffer.price)} → економія ${uah(plan.saving)}',
                        style: theme.textTheme.bodySmall,
                      ),
                  ],
                ),
              ],
            ),
            Text(
              plan.priceOffer.productTitle,
              style: theme.textTheme.bodySmall,
            ),
            ..._sellerNotes(theme),
            if (plan.steps.isNotEmpty) ...[
              const SizedBox(height: 8),
              for (var i = 0; i < plan.steps.length; i++)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${i + 1}) ${stepInstruction(plan.steps[i])}'),
                            if (plan.steps[i].offer.fromCatalog)
                              Text(
                                _catalogNote(plan.steps[i].offer),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.tertiary,
                                ),
                              ),
                          ],
                        ),
                      ),
                      ..._stepActions(context, plan.steps[i].offer),
                    ],
                  ),
                ),
            ] else
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('Ваші знижки тут не діють.'),
              ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 16,
              children: [
                Text('На касі: ${uah(plan.payNow)}'),
                if (plan.cashback > 0) Text('Кешбек: ${uah(plan.cashback)}'),
                for (final e in plan.pointsSpent.entries)
                  Text(
                    'Витрачено (${programById(e.key)?.pointsName ?? 'бали'}): '
                    '${e.value}',
                  ),
              ],
            ),
            if (url != null)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => launchUrl(Uri.parse(url)),
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('Відкрити в магазині'),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Пропозиція з каталогу: її може не бути саме в цього користувача.
  static String _catalogNote(Offer o) {
    final program = programById(o.programId)?.name ?? o.programId;
    return [
      'Перевірте в «$program», чи є у вас ця пропозиція '
          '(умови в каталозі перевірено ${date(o.catalogChecked!)}).',
      if (o.note != null) o.note!,
    ].join(' ');
  }

  /// Хто продає товар і чи діятимуть на нього промокоди магазину.
  List<Widget> _sellerNotes(ThemeData theme) {
    final p = plan.priceOffer;
    final storeOnly = [
      for (final s in plan.steps)
        if (s.offer.onlyStoreGoods) s.offer.title,
    ];
    return [
      if (p.sellerKind == SellerKind.partner)
        Text(
          'Продавець: ${p.seller ?? 'партнер магазину'}. Знижки, що діють '
          'лише на товари самого магазину, тут не враховано.',
          style: theme.textTheme.bodySmall,
        ),
      if (p.sellerKind == SellerKind.unknown && storeOnly.isNotEmpty)
        Text(
          'Перевірте продавця на сторінці товару: '
          '${storeOnly.map((t) => '«$t»').join(', ')} діє лише на товари '
          'самого магазину, не сторонніх продавців.',
          style: TextStyle(color: theme.colorScheme.error),
        ),
    ];
  }

  /// Кнопки біля кроку: скопіювати промокод або відкрити посилання знижки.
  List<Widget> _stepActions(BuildContext context, Offer o) {
    final code = o.redemption == Redemption.code ? o.code : null;
    final link = o.redemption == Redemption.link ? o.url : null;
    return [
      if (code != null)
        TextButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: code));
            if (context.mounted) {
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  SnackBar(content: Text('Промокод $code скопійовано.')),
                );
            }
          },
          icon: const Icon(Icons.copy, size: 18),
          label: const Text('Копіювати'),
        ),
      if (link != null && Uri.tryParse(link)?.hasScheme == true)
        TextButton.icon(
          onPressed: () => launchUrl(Uri.parse(link)),
          icon: const Icon(Icons.open_in_new, size: 18),
          label: const Text('Посилання'),
        ),
    ];
  }
}
