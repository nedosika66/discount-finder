import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../data/screen_text.dart';
import '../domain/catalog.dart';
import '../domain/models.dart';
import '../domain/offer_text.dart';
import 'format.dart';

/// Список знижок користувача з додаванням, редагуванням і нагадуваннями.
class OffersPage extends StatelessWidget {
  final AppState state;
  final ScreenTextReader screenText;

  /// Поточний час (у тестах — фіксований).
  final DateTime Function() now;

  const OffersPage({
    super.key,
    required this.state,
    this.screenText = const WindowsScreenTextReader(),
    this.now = DateTime.now,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final soon = state.expiringSoon();
        final byProgram = <String, List<Offer>>{};
        for (final o in state.offers) {
          byProgram.putIfAbsent(o.programId, () => []).add(o);
        }
        // Ctrl+V — вставити скріншот пропозиції з буфера обміну.
        return CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.keyV, control: true): () =>
                _fromScreenshot(context, source: ScreenshotSource.clipboard),
          },
          child: Focus(
            autofocus: true,
            child: _scaffold(context, soon, byProgram),
          ),
        );
      },
    );
  }

  Widget _scaffold(
    BuildContext context,
    List<Offer> soon,
    Map<String, List<Offer>> byProgram,
  ) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(context, null),
        icon: const Icon(Icons.add),
        label: const Text('Додати знижку'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Мої знижки',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
              OutlinedButton.icon(
                onPressed: () => _fromScreenshot(context),
                icon: const Icon(Icons.document_scanner_outlined),
                label: const Text('Зі скріншота'),
              ),
              PopupMenuButton<String>(
                tooltip: 'Перенесення даних',
                onSelected: (v) =>
                    v == 'export' ? _export(context) : _import(context),
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'export',
                    child: Text('Експорт у буфер обміну'),
                  ),
                  PopupMenuItem(
                    value: 'import',
                    child: Text('Імпорт з буфера обміну'),
                  ),
                ],
              ),
            ],
          ),
          if (soon.isNotEmpty)
            Card(
              color: Theme.of(context).colorScheme.errorContainer,
              child: ListTile(
                leading: const Icon(Icons.timer_outlined),
                title: const Text('Скоро закінчуються'),
                subtitle: Text(
                  soon
                      .map((o) => '${o.title} — до ${date(o.validUntil!)}')
                      .join('\n'),
                ),
              ),
            ),
          if (state.offers.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 32),
              child: Text(
                'Поки що знижок немає. Додайте промокод, кешбек картки '
                'або пропозицію, яку можна отримати за бали.',
                textAlign: TextAlign.center,
              ),
            ),
          for (final e in byProgram.entries) ...[
            const SizedBox(height: 16),
            Text(
              programById(e.key)?.name ?? e.key,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            for (final o in e.value)
              Card(
                child: ListTile(
                  title: Text(o.title),
                  subtitle: Text(_describe(o)),
                  trailing: Text(
                    benefitText(o),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  onTap: () => _edit(context, o),
                ),
              ),
          ],
        ],
      ),
    );
  }

  String _describe(Offer o) {
    final parts = <String>[
      o.storeIds.isEmpty
          ? 'усі магазини'
          : o.storeIds.map((s) => storeById(s)?.name ?? s).join(', '),
      if (o.categories.isNotEmpty)
        o.categories.map((c) => categories[c] ?? c).join(', '),
      if (o.minOrder > 0) 'від ${uah(o.minOrder)}',
      if (o.pointsCost > 0)
        '${o.pointsCost} ${programById(o.programId)?.pointsName ?? 'балів'}',
      if (o.validUntil != null) 'до ${date(o.validUntil!)}',
    ];
    return parts.join(' · ');
  }

  Future<void> _export(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: state.exportJson()));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Дані скопійовано. Вставте їх на іншому пристрої.'),
        ),
      );
    }
  }

  Future<void> _import(BuildContext context) async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    String msg;
    try {
      state.importJson(data?.text ?? '');
      msg = 'Дані імпортовано.';
    } catch (_) {
      msg = 'У буфері обміну немає даних цього додатку.';
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  Future<void> _fromScreenshot(
    BuildContext context, {
    ScreenshotSource? source,
  }) async {
    source ??= await showDialog<ScreenshotSource>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Знижка зі скріншота'),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(
              'Зробіть скріншот пропозиції в застосунку програми. '
              'На комп\'ютері: Win+Shift+S копіює частину екрана в буфер '
              'обміну, після цього тут можна просто натиснути Ctrl+V. '
              'Знімок із телефона збережіть на комп\'ютер.',
            ),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, ScreenshotSource.clipboard),
            child: const ListTile(
              leading: Icon(Icons.content_paste),
              title: Text('Вставити з буфера обміну'),
            ),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, ScreenshotSource.file),
            child: const ListTile(
              leading: Icon(Icons.image_outlined),
              title: Text('Вибрати файл зображення'),
            ),
          ),
        ],
      ),
    );
    if (source == null || !context.mounted) return;

    void say(String text) => ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
    List<String>? texts;
    try {
      texts = await screenText.read(source);
    } on ScreenTextException catch (e) {
      if (context.mounted) say(e.message);
      return;
    }
    if (!context.mounted) return;
    if (texts == null) {
      if (source == ScreenshotSource.clipboard) {
        say('У буфері обміну немає зображення.');
      }
      return;
    }
    final draft = parseOfferText(texts, now: now());
    if (draft.found == 0 && draft.value == null) {
      say('На зображенні не знайшлося тексту пропозиції.');
      return;
    }
    final fallback = programs
        .map((p) => p.id)
        .firstWhere(
          state.enabledPrograms.contains,
          orElse: () => programs.first.id,
        );
    await _edit(
      context,
      draft.toOffer(
        id: now().microsecondsSinceEpoch.toRadixString(36),
        fallbackProgram: fallback,
      ),
      fromScreenshot: true,
    );
  }

  Future<void> _edit(
    BuildContext context,
    Offer? offer, {
    bool fromScreenshot = false,
  }) async {
    final result = await showDialog<_EditResult>(
      context: context,
      builder: (_) => OfferDialog(offer: offer, fromScreenshot: fromScreenshot),
    );
    if (result == null) return;
    if (result.delete) {
      state.removeOffer(offer!.id);
    } else {
      state.upsertOffer(result.offer!);
      state.setProgramEnabled(result.offer!.programId, true);
    }
  }
}

class _EditResult {
  final Offer? offer;
  final bool delete;

  const _EditResult.save(this.offer) : delete = false;
  const _EditResult.delete() : offer = null, delete = true;
}

class OfferDialog extends StatefulWidget {
  final Offer? offer;

  /// [offer] — чернетка, розпізнана зі скріншота, а не наявна знижка.
  final bool fromScreenshot;

  const OfferDialog({super.key, this.offer, this.fromScreenshot = false});

  @override
  State<OfferDialog> createState() => _OfferDialogState();
}

class _OfferDialogState extends State<OfferDialog> {
  final _form = GlobalKey<FormState>();
  late String _programId;
  late BenefitType _type;
  late Redemption _redemption;
  late Set<String> _stores;
  late Set<String> _categories;
  DateTime? _validUntil;
  late bool _storeGoodsOnly;
  late final TextEditingController _title,
      _value,
      _minOrder,
      _maxBenefit,
      _share,
      _points,
      _code;

  @override
  void initState() {
    super.initState();
    final o = widget.offer;
    _programId = o?.programId ?? programs.first.id;
    _type = o?.type ?? BenefitType.fixedOff;
    _redemption = o?.redemption ?? Redemption.code;
    _stores = {...?o?.storeIds};
    _categories = {...?o?.categories};
    _validUntil = o?.validUntil;
    _storeGoodsOnly = o?.storeGoodsOnly ?? true;
    // 15.0 → «15», 2.5 → «2.5».
    String n(num? v) => v == null || v == 0
        ? ''
        : v == v.roundToDouble()
        ? '${v.toInt()}'
        : '$v';
    _title = TextEditingController(text: o?.title ?? '');
    _value = TextEditingController(text: n(o?.value));
    _minOrder = TextEditingController(text: n(o?.minOrder));
    _maxBenefit = TextEditingController(text: n(o?.maxBenefit));
    _share = TextEditingController(text: n(o?.maxSharePercent ?? 30));
    _points = TextEditingController(text: n(o?.pointsCost));
    _code = TextEditingController(text: o?.code ?? o?.url ?? '');
  }

  LoyaltyProgram get _program => programById(_programId)!;

  /// Які види знижок має сенс пропонувати для програми.
  List<BenefitType> get _types => switch (_program.kind) {
    ProgramKind.cardCashback ||
    ProgramKind.referralCashback => [BenefitType.cashbackPercent],
    ProgramKind.storeBonus => [
      BenefitType.bonusPayment,
      BenefitType.percentOff,
      BenefitType.fixedOff,
    ],
    _ => [BenefitType.fixedOff, BenefitType.percentOff],
  };

  @override
  Widget build(BuildContext context) {
    if (!_types.contains(_type)) _type = _types.first;
    final isBonus = _type == BenefitType.bonusPayment;
    final isCashback = _type == BenefitType.cashbackPercent;
    return AlertDialog(
      title: Text(
        widget.fromScreenshot
            ? 'Нова знижка зі скріншота'
            : widget.offer == null
            ? 'Нова знижка'
            : 'Редагувати знижку',
      ),
      content: SizedBox(
        width: 520,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.fromScreenshot)
                  Text(
                    'Перевірте поля: розпізнавання може помилятися, а програму, '
                    'магазини й термін не завжди видно на скріншоті.',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                DropdownButtonFormField<String>(
                  initialValue: _programId,
                  decoration: const InputDecoration(labelText: 'Програма'),
                  items: [
                    for (final p in programs)
                      DropdownMenuItem(value: p.id, child: Text(p.name)),
                  ],
                  onChanged: (v) => setState(() {
                    _programId = v!;
                    final store = _program.storeId;
                    if (store != null) _stores = {store};
                  }),
                ),
                TextFormField(
                  controller: _title,
                  decoration: const InputDecoration(
                    labelText: 'Назва',
                    hintText: 'напр. ROZETKA −200 ₴',
                  ),
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? 'Вкажіть назву' : null,
                ),
                DropdownButtonFormField<BenefitType>(
                  initialValue: _type,
                  decoration: const InputDecoration(labelText: 'Що дає'),
                  items: [
                    for (final t in _types)
                      DropdownMenuItem(value: t, child: Text(_typeName(t))),
                  ],
                  onChanged: (v) => setState(() => _type = v!),
                ),
                if (!isBonus)
                  _numField(
                    _value,
                    _type == BenefitType.fixedOff ? 'Сума, ₴' : 'Відсоток, %',
                    required: true,
                  ),
                if (isBonus)
                  _numField(
                    _share,
                    'Скільки % ціни можна оплатити бонусами',
                    required: true,
                  ),
                _numField(
                  _maxBenefit,
                  isCashback ? 'Макс. кешбек, ₴' : 'Макс. знижка, ₴',
                ),
                _numField(_minOrder, 'Мінімальна сума замовлення, ₴'),
                if (_program.pointsName != null && !isBonus)
                  _numField(
                    _points,
                    'Скільки коштує в балах (${_program.pointsName}), 0 — вже отримано',
                  ),
                if (!isCashback || _program.kind != ProgramKind.cardCashback)
                  DropdownButtonFormField<Redemption>(
                    initialValue: _redemption,
                    decoration: const InputDecoration(
                      labelText: 'Як застосувати',
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: Redemption.code,
                        child: Text('Промокод'),
                      ),
                      DropdownMenuItem(
                        value: Redemption.link,
                        child: Text('Посилання'),
                      ),
                      DropdownMenuItem(
                        value: Redemption.automatic,
                        child: Text('Автоматично'),
                      ),
                    ],
                    onChanged: (v) => setState(() => _redemption = v!),
                  ),
                if (_redemption != Redemption.automatic &&
                    _program.kind != ProgramKind.cardCashback)
                  TextFormField(
                    controller: _code,
                    decoration: InputDecoration(
                      labelText: _redemption == Redemption.link
                          ? 'Посилання'
                          : 'Промокод (якщо вже є)',
                    ),
                  ),
                const SizedBox(height: 12),
                _chips('Магазини (нічого не вибрано — усі)', {
                  for (final s in stores) s.id: s.name,
                }, _stores),
                if (_storeGoodsOnlyApplies)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Лише на товари самого магазину'),
                    subtitle: const Text(
                      'Не на товари сторонніх продавців '
                      'маркетплейса (Rozetka, Алло, Епіцентр)',
                    ),
                    value: _storeGoodsOnly,
                    onChanged: (v) => setState(() => _storeGoodsOnly = v),
                  ),
                _chips(
                  'Категорії (нічого не вибрано — усі)',
                  categories,
                  _categories,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _validUntil == null
                            ? 'Без терміну дії'
                            : 'Діє до ${date(_validUntil!)}',
                      ),
                    ),
                    TextButton(
                      onPressed: () async {
                        final now = DateTime.now();
                        final d = await showDatePicker(
                          context: context,
                          firstDate: now.subtract(const Duration(days: 1)),
                          lastDate: now.add(const Duration(days: 3650)),
                          initialDate: _validUntil ?? now,
                        );
                        if (d != null) setState(() => _validUntil = d);
                      },
                      child: const Text('Термін дії'),
                    ),
                    if (_validUntil != null)
                      IconButton(
                        tooltip: 'Прибрати термін',
                        onPressed: () => setState(() => _validUntil = null),
                        icon: const Icon(Icons.close),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        if (widget.offer != null && !widget.fromScreenshot)
          TextButton(
            onPressed: () => Navigator.pop(context, const _EditResult.delete()),
            child: const Text('Видалити'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Скасувати'),
        ),
        FilledButton(onPressed: _save, child: const Text('Зберегти')),
      ],
    );
  }

  Widget _numField(
    TextEditingController c,
    String label, {
    bool required = false,
  }) {
    return TextFormField(
      controller: c,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(labelText: label),
      validator: (v) {
        final t = (v ?? '').trim().replaceAll(',', '.');
        if (t.isEmpty) return required ? 'Обов’язкове поле' : null;
        return double.tryParse(t) == null ? 'Введіть число' : null;
      },
    );
  }

  Widget _chips(String label, Map<String, String> items, Set<String> selected) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final e in items.entries)
              FilterChip(
                label: Text(e.value),
                selected: selected.contains(e.key),
                onSelected: (v) => setState(
                  () => v ? selected.add(e.key) : selected.remove(e.key),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  static String _typeName(BenefitType t) => switch (t) {
    BenefitType.fixedOff => 'Знижка в гривнях',
    BenefitType.percentOff => 'Знижка у відсотках',
    BenefitType.cashbackPercent => 'Кешбек у відсотках',
    BenefitType.bonusPayment => 'Оплата частини покупки бонусами',
  };

  bool get _storeGoodsOnlyApplies =>
      _stores.isNotEmpty && _type != BenefitType.cashbackPercent;

  double? _d(TextEditingController c) =>
      double.tryParse(c.text.trim().replaceAll(',', '.'));

  void _save() {
    if (!_form.currentState!.validate()) return;
    final code = _code.text.trim();
    final offer = Offer(
      id:
          widget.offer?.id ??
          DateTime.now().microsecondsSinceEpoch.toRadixString(36),
      programId: _programId,
      title: _title.text.trim(),
      type: _type,
      value: _type == BenefitType.bonusPayment ? 0 : _d(_value)!,
      storeIds: _stores,
      categories: _categories,
      minOrder: _d(_minOrder) ?? 0,
      maxBenefit: _d(_maxBenefit),
      maxSharePercent: _type == BenefitType.bonusPayment ? _d(_share)! : 100,
      pointsCost: (_d(_points) ?? 0).round(),
      validUntil: _validUntil,
      redemption: _program.kind == ProgramKind.cardCashback
          ? Redemption.automatic
          : _redemption,
      code: _redemption == Redemption.code && code.isNotEmpty ? code : null,
      url: _redemption == Redemption.link && code.isNotEmpty ? code : null,
      storeGoodsOnly: _storeGoodsOnlyApplies ? _storeGoodsOnly : null,
    );
    Navigator.pop(context, _EditResult.save(offer));
  }
}
