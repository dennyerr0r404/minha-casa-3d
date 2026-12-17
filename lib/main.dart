import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'screens/export_screen.dart';
import 'screens/guide_screen.dart';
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

/// O app. Escuta o tema escolhido (e o tema do celular, na opção
/// "Igual ao celular") e troca a paleta de cores na hora.
class MinhaCasaApp extends StatefulWidget {
  const MinhaCasaApp({super.key});

  @override
  State<MinhaCasaApp> createState() => _MinhaCasaAppState();
}

class _MinhaCasaAppState extends State<MinhaCasaApp>
    with WidgetsBindingObserver {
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

  @override
  void didChangePlatformBrightness() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.read(context);
    return ValueListenableBuilder<ThemeChoice>(
      valueListenable: store.themeNotifier,
      builder: (context, choice, _) {
        final dark = resolveDark(choice,
            WidgetsBinding.instance.platformDispatcher.platformBrightness);
        usePalette(dark ? kDarkPalette : kLightPalette);
        // A chave muda com o tema: as telas são refeitas com as novas cores.
        return _app(ValueKey<bool>(dark));
      },
    );
  }

  Widget _app(Key key) => MaterialApp(
        key: key,
        title: 'Metro a Metro',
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

  /// Abas visitadas, para o gesto de voltar retornar à anterior.
  final List<int> _history = [];
  DateTime? _lastBack;
  bool _guideChecked = false;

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

  void _goTab(int i) {
    if (i == _tab) return;
    setState(() {
      _history
        ..remove(i)
        ..add(_tab);
      _tab = i;
    });
  }

  /// Voltar do celular: sai do modo da tela, volta à aba anterior e só
  /// fecha o app com dois toques seguidos na tela inicial.
  void _onBack() {
    if (TabBackHandlers.handle(_tab)) return;
    if (_history.isNotEmpty) {
      setState(() => _tab = _history.removeLast());
      return;
    }
    if (_tab != 0) {
      setState(() => _tab = 0);
      return;
    }
    final now = DateTime.now();
    final last = _lastBack;
    if (last != null && now.difference(last) < const Duration(seconds: 2)) {
      StoreScope.read(context).saveNow().whenComplete(SystemNavigator.pop);
      return;
    }
    _lastBack = now;
    showMessage(context, 'Toque em voltar de novo para sair.');
  }

  void _maybeShowGuide(AppStore store) {
    if (_guideChecked) return;
    _guideChecked = true;
    if (store.guideSeen) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.push(
          context,
          MaterialPageRoute<void>(
              fullscreenDialog: true, builder: (_) => const GuideScreen()));
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    if (!store.loaded) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    _maybeShowGuide(store);
    final pages = [
      HomeScreen(onGoTab: _goTab),
      const PlanScreen(embedded: true),
      MeasureScreen(onGoTab: _goTab),
      const ObraScreen(),
      const ExportScreen(),
    ];
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Scaffold(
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
    ),
    );
  }
}
