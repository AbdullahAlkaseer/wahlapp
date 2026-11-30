import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'firebase_options.dart';
import 'screens/login_screen.dart';
import 'theme/app_theme.dart';
import 'theme/premium_background.dart';
import 'services/crypto_benchmark.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  static MyAppState? of(BuildContext context) {
    return context.findAncestorStateOfType<MyAppState>();
  }

  @override
  State<MyApp> createState() => MyAppState();
}

class MyAppState extends State<MyApp> {
  Locale _locale = const Locale('de');

  bool _benchmarkRunning = false;

  Locale get currentLocale => _locale;

  String _supportedLanguage(String code) {
    return const {'de', 'en', 'ar'}.contains(code) ? code : 'de';
  }

  @override
  void initState() {
    super.initState();
    _loadLanguage();
  }

  Future<void> _loadLanguage() async {
    final prefs = await SharedPreferences.getInstance();
    final savedLanguage = prefs.getString('wahlapp_language') ?? 'de';

    if (!mounted) return;

    setState(() {
      _locale = Locale(_supportedLanguage(savedLanguage));
    });
  }

  Future<void> setLanguage(String languageCode) async {
    final selectedLanguage = _supportedLanguage(languageCode);
    final prefs = await SharedPreferences.getInstance();

    await prefs.setString('wahlapp_language', selectedLanguage);

    if (!mounted) return;

    setState(() {
      _locale = Locale(selectedLanguage);
    });
  }

  Future<void> _runBenchmark() async {
    if (_benchmarkRunning) return;

    setState(() {
      _benchmarkRunning = true;
    });

    try {
      await Future.delayed(const Duration(milliseconds: 300));

      await CryptoBenchmark.run();
    } catch (e) {
      debugPrint('Benchmark-Fehler: $e');
    } finally {
      if (mounted) {
        setState(() {
          _benchmarkRunning = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'WahlApp',
      locale: _locale,
      supportedLocales: const [
        Locale('de'),
        Locale('en'),
        Locale('ar'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      theme: AppTheme.dark,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.dark,
      builder: (context, child) {
        return Stack(
          children: [
            const Positioned.fill(
              child: PremiumBackground(),
            ),
            if (child != null) child,
          ],
        );
      },
      home: Stack(
        children: [
          const LoginScreen(),
          Positioned(
            bottom: 20,
            right: 20,
            child: ElevatedButton(
              onPressed:
                  _benchmarkRunning ? null : _runBenchmark,
              child: Text(
                _benchmarkRunning
                    ? 'Test läuft ...'
                    : 'Performance testen',
              ),
            ),
          ),
        ],
      ),
    );
  }
}