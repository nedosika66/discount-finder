import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';

import 'package:material_ui/material_ui.dart';

import 'package:http/http.dart' as http;

import 'data/app_state.dart';
import 'data/monobank.dart';
import 'data/offer_catalog.dart';
import 'data/price_search.dart';
import 'data/store_sources.dart';
import 'data/updates.dart';
import 'ui/deals_page.dart';
import 'ui/offers_page.dart';
import 'ui/programs_page.dart';
import 'ui/search_page.dart';
import 'ui/update_banner.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState();
  await state.load();
  final client = http.Client();
  // Каталог пропозицій: одразу — вбудований або збережений, у фоні — свіжий.
  final catalogs = CatalogLoader(
    client,
    dir: await getApplicationSupportDirectory(),
  );
  state.setCatalog(
    await catalogs.local(await rootBundle.loadString('catalog/offers.json')),
  );
  unawaited(
    catalogs.refresh(state.catalog).then((c) {
      if (c != null) state.setCatalog(c);
    }),
  );
  runApp(
    DiscountFinderApp(
      state: state,
      sources: defaultSources(client),
      monobank: MonobankService(tokens: SecureTokenStore(), client: client),
      updates: Platform.isWindows ? UpdateChecker(client) : null,
    ),
  );
}

class DiscountFinderApp extends StatelessWidget {
  final AppState state;
  final List<PriceSource> sources;
  final MonobankService? monobank;

  /// Оновлення програми (лише Windows-версія з інсталятором).
  final UpdateChecker? updates;

  const DiscountFinderApp({
    super.key,
    required this.state,
    this.sources = const [],
    this.monobank,
    this.updates,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Вигідна покупка',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2E7D5B)),
        useMaterial3: true,
      ),
      home: HomeShell(
        state: state,
        sources: sources,
        monobank: monobank,
        updates: updates,
      ),
    );
  }
}

class HomeShell extends StatefulWidget {
  final AppState state;
  final List<PriceSource> sources;
  final MonobankService? monobank;
  final UpdateChecker? updates;

  const HomeShell({
    super.key,
    required this.state,
    required this.sources,
    this.monobank,
    this.updates,
  });

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  static const _destinations = [
    (Icons.search, 'Пошук'),
    (Icons.local_offer_outlined, 'Пропозиції'),
    (Icons.loyalty_outlined, 'Мої програми'),
    (Icons.confirmation_number_outlined, 'Мої знижки'),
  ];

  @override
  Widget build(BuildContext context) {
    final pages = [
      SearchPage(state: widget.state, sources: widget.sources),
      DealsPage(state: widget.state),
      ProgramsPage(state: widget.state, monobank: widget.monobank),
      OffersPage(state: widget.state),
    ];
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final updates = widget.updates;
    final body = Column(
      children: [
        UpdateBanner(
          check: updates != null && updates.enabled ? updates.check : null,
          install: (u) async => updates!.install(u),
        ),
        Expanded(
          child: IndexedStack(index: _tab, children: pages),
        ),
      ],
    );

    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: _tab,
              onDestinationSelected: (i) => setState(() => _tab = i),
              labelType: NavigationRailLabelType.all,
              destinations: [
                for (final d in _destinations)
                  NavigationRailDestination(
                    icon: Icon(d.$1),
                    label: Text(d.$2),
                  ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: body),
          ],
        ),
      );
    }
    return Scaffold(
      body: SafeArea(child: body),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          for (final d in _destinations)
            NavigationDestination(icon: Icon(d.$1), label: d.$2),
        ],
      ),
    );
  }
}
