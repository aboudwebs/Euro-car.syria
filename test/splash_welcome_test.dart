import 'dart:convert';

import 'package:euro_cars/app.dart';
import 'package:euro_cars/core/session_store.dart';
import 'package:euro_cars/screens/auth/unified_auth_screen.dart';
import 'package:euro_cars/screens/home/home_screen.dart';
import 'package:euro_cars/screens/splash/animated_splash_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_server.dart';
import 'support/fixtures.dart';
import 'support/memory_store.dart';

Future<void> _loadAppFont() async {
  try {
    final FontLoader loader = FontLoader('Tajawal');
    for (final String name in <String>['Regular', 'Medium', 'Bold', 'ExtraBold', 'Black']) {
      loader.addFont(rootBundle.load('assets/fonts/Tajawal-$name.ttf'));
    }
    await loader.load();
  } catch (_) {}
}

void _usePhoneScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2160);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
}

FakeServer _signedInServer(Map<String, dynamic> account) {
  return FakeServer()
    ..reply('GET', '/api/parts', <String, dynamic>{'parts': catalogJson()})
    ..reply('GET', '/api/workshops', <String, dynamic>{'workshops': <Object>[]})
    ..reply('GET', '/api/account/avatar', <String, dynamic>{'error': 'no photo'}, 404)
    ..reply('GET', '/api/auth', <String, dynamic>{'user': account})
    ..reply('GET', '/api/orders', <String, dynamic>{'orders': <Object>[]})
    ..reply('GET', '/api/special-requests', <String, dynamic>{'requests': <Object>[]})
    ..reply('GET', '/api/notifications', <String, dynamic>{'notifications': <Object>[]})
    ..reply('GET', '/api/workshop/dashboard', <String, dynamic>{
      'user': account,
      'orders': <Object>[],
      'ledger': <Object>[],
    });
}

void main() {
  setUpAll(_loadAppFont);

  testWidgets('cold launch plays single intro video (#050A1B), transitions to welcome, and pins top-start back icon across role views', (WidgetTester tester) async {
    _usePhoneScreen(tester);
    final MemoryStore store = MemoryStore(<String, String>{'euro_intro_seen_v1': '1'});
    await tester.pumpWidget(
      EuroApp(
        store: store,
        httpClient: FakeServer().client,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final Finder splashFinder = find.byType(EuroSplashScreen);
    expect(splashFinder, findsOneWidget);
    final EuroSplashScreenState splashState = tester.state<EuroSplashScreenState>(splashFinder);
    expect(splashState.selectedAsset, EuroSplashScreenState.introAsset);
    expect(splashState.selectedAsset, 'assets/videos/euro_intro.mp4');
    expect(splashState.activeSafetyTimeout, EuroSplashScreenState.safetyTimeout);
    expect(await store.read('has_seen_full_splash'), isNull);

    final Scaffold splashScaffold = tester.widget<Scaffold>(
      find.descendant(of: splashFinder, matching: find.byType(Scaffold)),
    );
    expect(splashScaffold.backgroundColor, const Color(0xFF050A1B));
    expect(find.descendant(of: splashFinder, matching: find.byType(SafeArea)), findsNothing);
    expect(find.descendant(of: splashFinder, matching: find.byType(AspectRatio)), findsNothing);
    expect(tester.getSize(splashFinder), tester.getSize(find.byType(MaterialApp)));

    // Complete fallback + fade-out + cross-fade transition.
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pumpAndSettle();

    expect(find.byType(EuroSplashScreen), findsNothing);
    expect(find.byType(UnifiedAuthScreen), findsOneWidget);

    // Welcome screen checks.
    final Finder welcomeLogo = find.ancestor(
      of: find.byWidgetPredicate(
        (Widget w) => w is Image && w.image is AssetImage && (w.image as AssetImage).assetName == 'branding/icon_1024.png',
      ),
      matching: find.byType(ClipRRect),
    );
    expect(welcomeLogo, findsOneWidget);
    expect(tester.widget<ClipRRect>(welcomeLogo).borderRadius, BorderRadius.circular(20));

    final double subtitleBottom = tester.getBottomLeft(find.text('اختر نوع حسابك للمتابعة')).dy;
    final double cardTop = tester.getTopLeft(find.text('أهلاً بك في Euro Parts')).dy;
    expect(cardTop - subtitleBottom, lessThan(60));

    expect(find.text('شركة / ورشة'), findsOneWidget);
    expect(find.text('مسوّق'), findsOneWidget);
    expect(find.text('عميل'), findsOneWidget);
    expect(find.text('متابعة كضيف — تصفح متجر اليورو فقط'), findsOneWidget);
    expect(find.text('Euro Parts · قطع غيار السيارات الأوروبية'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_back_ios_new_rounded), findsNothing);

    // Test pinned top-start back icon on all 3 role registration views (and bottom text button removed).
    final double screenCenterX = tester.getCenter(find.byType(UnifiedAuthScreen)).dx;
    for (final String role in <String>['شركة / ورشة', 'مسوّق', 'عميل']) {
      await tester.tap(find.text(role));
      await tester.pumpAndSettle();

      expect(find.text('العودة للبداية'), findsNothing);
      final Finder backIcon = find.byIcon(Icons.arrow_back_ios_new_rounded);
      expect(backIcon, findsOneWidget, reason: 'missing pinned back icon for $role');
      // In Arabic RTL, top-start is top-right (dx > screenCenterX).
      expect(tester.getCenter(backIcon).dx, greaterThan(screenCenterX));
      expect(tester.getCenter(backIcon).dy, lessThan(120));

      await tester.tap(backIcon);
      await tester.pumpAndSettle();
      expect(find.text('اختر نوع حسابك للمتابعة'), findsOneWidget);
    }

    expect(tester.takeException(), isNull);
  });

  testWidgets('signed-in cold launch plays single intro video, preloads Home data, and never replays splash', (WidgetTester tester) async {
    _usePhoneScreen(tester);
    final Map<String, dynamic> account = workshopJson();
    final FakeServer server = _signedInServer(account);
    final MemoryStore store = MemoryStore(<String, String>{
      tokenKey: 'tok-1',
      userKey: jsonEncode(account),
      themeKey: 'dark',
    });

    await tester.pumpWidget(EuroApp(store: store, httpClient: server.client));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // Always plays the single euro_intro.mp4 asset while background preload runs.
    final Finder splashFinder = find.byType(EuroSplashScreen);
    expect(splashFinder, findsOneWidget);
    final EuroSplashScreenState splashState = tester.state<EuroSplashScreenState>(splashFinder);
    expect(splashState.selectedAsset, EuroSplashScreenState.introAsset);
    expect(splashState.activeSafetyTimeout, EuroSplashScreenState.safetyTimeout);
    expect(server.requestsTo('GET', '/api/parts'), hasLength(1));

    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pumpAndSettle();

    expect(find.byType(EuroSplashScreen), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);

    // Switching tabs must never replay splash.
    await tester.tap(find.text('السلة').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('الرئيسية').last);
    await tester.pumpAndSettle();
    expect(find.byType(EuroSplashScreen), findsNothing);

    // Returning from background must never replay splash.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(EuroSplashScreen), findsNothing);

    // Switching language rebuilds HomeShell via displayVersion; splash must still not replay.
    await tester.tap(find.byIcon(Icons.how_to_reg_outlined));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('اللغة'), 300, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.text('English'));
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.byType(EuroSplashScreen), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('splash video does not restart or flash when SYP rate updates displayVersion mid-playback', (WidgetTester tester) async {
    _usePhoneScreen(tester);
    final Map<String, dynamic> account = workshopJson();
    final FakeServer server = _signedInServer(account)
      ..reply('GET', '/api/syp-rate', <String, dynamic>{
        'canUseSypInvoices': true,
        'rate': 15000,
      });
    final MemoryStore store = MemoryStore(<String, String>{
      tokenKey: 'tok-1',
      userKey: jsonEncode(account),
      currencyKey: 'SYP',
    });

    await tester.pumpWidget(EuroApp(store: store, httpClient: server.client));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    final Finder splashFinder = find.byType(EuroSplashScreen);
    expect(splashFinder, findsOneWidget);
    final State initialSplashState = tester.state(splashFinder);

    // Let background restore() + SYP rate fetch complete mid-splash (increments displayVersion).
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(EuroSplashScreen), findsOneWidget);
    expect(identical(tester.state(splashFinder), initialSplashState), isTrue);

    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pumpAndSettle();

    expect(find.byType(EuroSplashScreen), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
