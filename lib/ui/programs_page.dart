import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../data/monobank.dart';
import '../domain/catalog.dart';
import '../domain/models.dart';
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
          Text('Мої програми', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 4),
          const Text('Увімкніть програми, якими користуєтесь. '
              'Знижки з вимкнених програм у розрахунку не враховуються.'),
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(children: [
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
                  builder: (_) =>
                      MonobankPage(state: state, service: monobank!),
                ),
              ),
              icon: const Icon(Icons.receipt_long),
              label: const Text('Кешбек з виписки'),
            ),
          ],
        ]),
      ),
    );
  }
}
