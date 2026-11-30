import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../controllers/gyj_controller.dart';
import '../models/api_exception.dart';
import '../theme/app_theme.dart';
import 'home_shell.dart';
import 'login_screen.dart';

class GyjJardinesApp extends StatefulWidget {
  const GyjJardinesApp({super.key});

  @override
  State<GyjJardinesApp> createState() => _GyjJardinesAppState();
}

class _GyjJardinesAppState extends State<GyjJardinesApp> {
  final GyjController store = GyjController();
  bool ready = false;
  final _preferences = SharedPreferencesAsync();
  ThemeMode _themeMode = ThemeMode.system;

  Future<void> _restoreTheme() async {
    final dark = await _preferences.getBool('manten_dark_mode');
    if (mounted && dark != null) {
      setState(() => _themeMode = dark ? ThemeMode.dark : ThemeMode.light);
    }
  }

  Future<void> _toggleTheme() async {
    final dark = _themeMode == ThemeMode.system
        ? WidgetsBinding.instance.platformDispatcher.platformBrightness ==
              Brightness.dark
        : _themeMode == ThemeMode.dark;
    setState(() => _themeMode = dark ? ThemeMode.light : ThemeMode.dark);
    try {
      await _preferences.setBool('manten_dark_mode', !dark);
    } catch (_) {
      // El tema elegido sigue activo durante esta sesión.
    }
  }

  bool get loggedIn => store.currentUser != null;

  @override
  void initState() {
    super.initState();
    store.addListener(_sessionChanged);
    _restoreTheme().catchError((Object _) {});
    _load();
  }

  void _sessionChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    try {
      await store.initialize();
    } catch (error) {
      store.connectionError = formatApiError(error);
    } finally {
      if (mounted) setState(() => ready = true);
    }
  }

  @override
  void dispose() {
    store.removeListener(_sessionChanged);
    store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      key: ValueKey(loggedIn),
      title: 'GyJ Jardines S.A.C.',
      debugShowCheckedModeBanner: false,
      theme: mantenTheme(Brightness.light),
      darkTheme: mantenTheme(Brightness.dark),
      themeMode: _themeMode,
      home: !ready
          ? const _LoadingScreen()
          : loggedIn
          ? HomeShell(
              key: ValueKey(store.role),
              store: store,
              userName: store.currentUser?['name']?.toString() ?? 'Usuario',
              userRole: store.role ?? '',
              onLogout: store.signOut,
              onThemeChanged: _toggleTheme,
            )
          : LoginScreen(store: store, onThemeChanged: _toggleTheme),
    );
  }
}

class _LoadingScreen extends StatelessWidget {
  const _LoadingScreen();

  @override
  Widget build(BuildContext context) => const Scaffold(
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(),
          SizedBox(height: 16),
          Text('Conectando con MANTEN...'),
        ],
      ),
    ),
  );
}
