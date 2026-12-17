import 'package:material_ui/material_ui.dart';

import 'data/app_state.dart';
import 'data/price_search.dart';
import 'data/store_sources.dart';
import 'ui/offers_page.dart';
import 'ui/programs_page.dart';
import 'ui/search_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState();
  await state.load();
  runApp(DiscountFinderApp(state: state, sources: defaultSources()));
}

class DiscountFinderApp extends StatelessWidget {
  final AppState state;
  final List<PriceSource> sources;

  const DiscountFinderApp({
    super.key,
    required this.state,
    this.sources = const [],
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
      home: HomeShell(state: state, sources: sources),
    );
  }
}

class HomeShell extends StatefulWidget {
  final AppState state;
  final List<PriceSource> sources;

  const HomeShell({super.key, required this.state, required this.sources});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  static const _destinations = [
    (Icons.search, 'Пошук'),
    (Icons.loyalty_outlined, 'Мої програми'),
    (Icons.confirmation_number_outlined, 'Мої знижки'),
  ];

  @override
  Widget build(BuildContext context) {
    final pages = [
      SearchPage(state: widget.state, sources: widget.sources),
      ProgramsPage(state: widget.state),
      OffersPage(state: widget.state),
    ];
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final body = IndexedStack(index: _tab, children: pages);

    if (wide) {
      return Scaffold(
        body: Row(children: [
          NavigationRail(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            labelType: NavigationRailLabelType.all,
            destinations: [
              for (final d in _destinations)
                NavigationRailDestination(icon: Icon(d.$1), label: Text(d.$2)),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(child: body),
        ]),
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
