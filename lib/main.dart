import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'screens/export_screen.dart';
import 'screens/home_screen.dart';
import 'screens/measure_screen.dart';
import 'screens/obra_screen.dart';
import 'screens/plan_screen.dart';
import 'store.dart';
import 'ui.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final store = AppStore();
  runApp(StoreScope(store: store, child: const MinhaCasaApp()));
  store.load();
}

class MinhaCasaApp extends StatelessWidget {
  const MinhaCasaApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Minha Casa 3D',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        // Textos do sistema (datas, copiar/colar, botões) em português.
        locale: const Locale('pt', 'BR'),
        supportedLocales: const [Locale('pt', 'BR')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const RootShell(),
      );
}

/// Barra de abas: Início, Planta, Medir, Obra, Exportar.
class RootShell extends StatefulWidget {
  const RootShell({super.key});

  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> with WidgetsBindingObserver {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Salva na hora se o app for para segundo plano ou for fechado.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      StoreScope.read(context).saveNow();
    }
  }

  void _goTab(int i) => setState(() => _tab = i);

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    if (!store.loaded) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final pages = [
      HomeScreen(onGoTab: _goTab),
      const PlanScreen(),
      MeasureScreen(onGoTab: _goTab),
      const ObraScreen(),
      const ExportScreen(),
    ];
    return Scaffold(
      body: IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: _goTab,
        indicatorColor: kGreenSoft,
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home),
              label: 'Início'),
          NavigationDestination(
              icon: Icon(Icons.grid_view_outlined),
              selectedIcon: Icon(Icons.grid_view),
              label: 'Planta'),
          NavigationDestination(
              icon: Icon(Icons.straighten_outlined),
              selectedIcon: Icon(Icons.straighten),
              label: 'Medir'),
          NavigationDestination(
              icon: Icon(Icons.photo_library_outlined),
              selectedIcon: Icon(Icons.photo_library),
              label: 'Obra'),
          NavigationDestination(
              icon: Icon(Icons.ios_share_outlined),
              selectedIcon: Icon(Icons.ios_share),
              label: 'Exportar'),
        ],
      ),
    );
  }
}
