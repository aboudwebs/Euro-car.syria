// The root widget: owns the application state, applies the theme and decides which area to show
// (startup spinner, sign-in / registration, or the main app).

import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:app_links/app_links.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:http/http.dart' as http;

import 'core/api_client.dart';
import 'core/config.dart';
import 'core/session_store.dart';
import 'core/referral.dart';
import 'screens/auth/auth_flow.dart';
import 'screens/home/home_shell.dart';
import 'screens/splash/animated_splash_screen.dart';
import 'state/app_state.dart';
import 'theme/app_theme.dart';
import 'theme/palette.dart';

class EuroApp extends StatefulWidget {
  /// [store] and [httpClient] exist so tests can run the whole app without a device or a network.
  const EuroApp({super.key, this.store, this.httpClient});

  final SessionStore? store;
  final http.Client? httpClient;

  @override
  State<EuroApp> createState() => _EuroAppState();
}

class _EuroAppState extends State<EuroApp> with WidgetsBindingObserver {
  late final AppState _state;
  late final ThemeData _lightTheme;
  late final ThemeData _darkTheme;
  final AppLinks _appLinks = AppLinks();
  StreamSubscription<Uri>? _linkSubscription;
  bool _splashDone = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lightTheme = buildTheme(Brightness.light);
    _darkTheme = buildTheme(Brightness.dark);
    _state = AppState(
      api: ApiClient(baseUrl: apiBase, client: widget.httpClient),
      store: widget.store ?? SecureSessionStore(),
    );
    unawaited(_state.restore());
    unawaited(_initializeAppLinks());
  }

  void _completeSplash() {
    if (!mounted || _splashDone) return;
    setState(() => _splashDone = true);
  }

  Future<void> _initializeAppLinks() async {
    _linkSubscription = _appLinks.uriLinkStream.listen(_handleAppLink, onError: (Object error) {
      debugPrint('EURO referral link stream error: $error');
    });
    try {
      final Uri? initial = await _appLinks.getInitialLink();
      if (initial != null) _handleAppLink(initial);
    } catch (error) {
      debugPrint('EURO initial referral link error: $error');
    }
  }

  void _handleAppLink(Uri uri) {
    if (uri.scheme != 'eurocars' || uri.host != 'referral') return;
    final ReferralInput referral = parseReferral(uri.toString());
    if (referral.isSigned) _state.setPendingReferral(referral);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _state.refreshOnResume();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_linkSubscription?.cancel());
    _state.dispose();
    _state.api.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: _state,
      child: ListenableBuilder(
        listenable: _state,
        builder: (BuildContext context, Widget? child) {
          return MaterialApp(
            // A new key rebuilds the whole tree when the language or the displayed currency changes, so every
            // screen (also the ones holding already formatted prices) shows the new choice.
            key: ValueKey<int>(_state.displayVersion),
            title: 'Euro Parts',
            debugShowCheckedModeBanner: false,
            theme: _lightTheme,
            darkTheme: _darkTheme,
            themeMode: _state.themeMode,
            locale: Locale(_state.language),
            supportedLocales: const <Locale>[Locale('ar'), Locale('en')],
            localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            builder: _withSystemBars,
            home: _Gate(
              showSplash: !_splashDone,
              onSplashComplete: _completeSplash,
            ),
          );
        },
      ),
    );
  }

  /// Keeps the status and navigation bars readable in both themes.
  Widget _withSystemBars(BuildContext context, Widget? child) {
    final bool dark = Theme.of(context).brightness == Brightness.dark;
    final Palette p = dark ? Palette.dark : Palette.light;
    final SystemUiOverlayStyle style = (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: dark ? p.bg : p.panel,
      systemNavigationBarIconBrightness: dark ? Brightness.light : Brightness.dark,
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: style,
      child: child ?? const SizedBox.shrink(),
    );
  }
}

/// Chooses the area to show from the session status and handles the one-time cold-launch splash transition.
class _Gate extends StatelessWidget {
  const _Gate({required this.showSplash, required this.onSplashComplete});

  final bool showSplash;
  final VoidCallback onSplashComplete;

  @override
  Widget build(BuildContext context) {
    final AppState state = AppScope.of(context);
    final Widget child;
    if (showSplash || state.status == SessionStatus.restoring) {
      child = AnimatedSplashScreen(
        key: const ValueKey<String>('splash'),
        onCompleted: onSplashComplete,
      );
    } else if (state.status == SessionStatus.signedOut) {
      child = AuthFlow(
        key: const ValueKey<String>('auth'),
        initialReferral: state.takePendingReferral(),
      );
    } else {
      child = const HomeShell(key: ValueKey<String>('home'));
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 420),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (Widget target, Animation<double> animation) {
        final Widget faded = FadeTransition(opacity: animation, child: target);
        if (target.key == const ValueKey<String>('home')) {
          return ScaleTransition(
            scale: Tween<double>(begin: 0.98, end: 1.0).animate(animation),
            child: faded,
          );
        }
        return faded;
      },
      child: child,
    );
  }
}
