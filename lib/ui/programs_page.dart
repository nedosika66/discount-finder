import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../data/monobank.dart';
import '../domain/catalog.dart';
import '../domain/models.dart';
import 'format.dart';
import 'monobank_page.dart';

/// Каталог програм лояльності: вмикаєте ті, що у вас є, і вводите баланс балів.
class ProgramsPage extends StatelessWidget {
  final AppState state;
  final MonobankService? monobank;

  const ProgramsPage({super.key, required this.state, this.monobank});

  static const _groups = [
    (ProgramKind.pointsExchange, 'Бали → промокоди партнерів'),
    (ProgramKind.membership, 'Клуби з промокодами'),
    (ProgramKind.cardCashback, 'Кешбек картки'),
    (ProgramKind.referralCashback, 'Кешбек-сервіси (через посилання)'),
    (ProgramKind.storeBonus, 'Бонуси магазинів'),
  ];

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Мої програми',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 4),
          const Text(
            'Увімкніть програми, якими користуєтесь, і вкажіть баланс '
            'балів. Відомі пропозиції цих програм програма врахує сама; '
            'зніміть галочку з тих, яких у вас немає.',
          ),
          if (state.catalog.offers.isNotEmpty)
            Text(
              'Каталог пропозицій оновлено ${date(state.catalog.updated)}.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          for (final g in _groups) ...[
            const SizedBox(height: 16),
            Text(g.$2, style: Theme.of(context).textTheme.titleMedium),
            for (final p in programs.where((p) => p.kind == g.$1))
              _ProgramTile(state: state, program: p, monobank: monobank),
          ],
        ],
      ),
    );
  }
}

class _ProgramTile extends StatelessWidget {
  final AppState state;
  final LoyaltyProgram program;
  final MonobankService? monobank;

  const _ProgramTile({
    required this.state,
    required this.program,
    this.monobank,
  });

  @override
  Widget build(BuildContext context) {
    final on = state.enabledPrograms.contains(program.id);
    final hasPoints = program.pointsName != null;
    final known = state.catalogOffersOf(program.id);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Column(
          children: [
            _header(context, on, hasPoints),
            if (known.isNotEmpty)
              _CatalogOffers(state: state, offers: known, on: on),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context, bool on, bool hasPoints) {
    return Row(
      children: [
        Expanded(
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(program.name),
            value: on,
            onChanged: (v) => state.setProgramEnabled(program.id, v),
          ),
        ),
        if (on && hasPoints) ...[
          const SizedBox(width: 12),
          SizedBox(
            width: 170,
            child: TextFormField(
              key: ValueKey('balance-${program.id}'),
              initialValue: '${state.balances[program.id] ?? 0}',
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'Баланс: ${program.pointsName}',
                isDense: true,
              ),
              onChanged: (v) =>
                  state.setBalance(program.id, int.tryParse(v.trim()) ?? 0),
            ),
          ),
        ],
        if (on && program.id == 'monobank' && monobank != null) ...[
          const SizedBox(width: 12),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => MonobankPage(state: state, service: monobank!),
              ),
            ),
            icon: const Icon(Icons.receipt_long),
            label: const Text('Кешбек з виписки'),
          ),
        ],
      ],
    );
  }
}

/// Відомі пропозиції програми з каталогу. Галочка — «у мене це є».
class _CatalogOffers extends StatelessWidget {
  final AppState state;
  final List<Offer> offers;
  final bool on;

  const _CatalogOffers({
    required this.state,
    required this.offers,
    required this.on,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final active = offers
        .where((o) => !state.hiddenCatalogOffers.contains(o.id))
        .length;
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: Text(
        on
            ? 'Пропозиції: враховується $active з ${offers.length}'
            : 'Відомих пропозицій: ${offers.length}',
        style: theme.textTheme.bodyMedium,
      ),
      children: [
        for (final o in offers)
          CheckboxListTile(
            key: ValueKey('catalog-${o.id}'),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: !state.hiddenCatalogOffers.contains(o.id),
            onChanged: on
                ? (v) => state.setCatalogOfferAvailable(o.id, v ?? false)
                : null,
            title: Text(
              o.value > 0 || o.type == BenefitType.bonusPayment
                  ? '${o.merchant == null ? '' : '${o.merchant} — '}${o.title} (${benefitText(o)})'
                  : '${o.merchant == null ? '' : '${o.merchant} — '}${o.title}',
            ),
            subtitle: Text(
              [
                conditionsText(o),
                if (o.note != null) o.note!,
                'Перевірено ${date(o.catalogChecked!)}',
              ].join('\n'),
            ),
          ),
      ],
    );
  }
}
