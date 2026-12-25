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

  testWidgets('EuroSplashScreen renders 5s metallic CustomPainter logo, LTR EURO text, and transitions to redesigned welcome screen', (WidgetTester tester) async {
    _usePhoneScreen(tester);
    await tester.pumpWidget(
      EuroApp(
        store: MemoryStore(<String, String>{'euro_intro_seen_v1': '1'}),
        httpClient: FakeServer().client,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 3500));

    final Finder splashFinder = find.byType(EuroSplashScreen);
    expect(splashFinder, findsOneWidget);
    final EuroSplashScreen splashWidget = tester.widget<EuroSplashScreen>(splashFinder);
    expect(splashWidget.duration, const Duration(seconds: 5));

    // Dark navy background (#040A18) + CustomPainter metallic logo + explicit LTR EURO text.
    final Scaffold splashScaffold = tester.widget<Scaffold>(
      find.descendant(of: splashFinder, matching: find.byType(Scaffold)),
    );
    expect(splashScaffold.backgroundColor, const Color(0xFF040A18));
    expect(
      find.descendant(of: splashFinder, matching: find.byType(CustomPaint)),
      findsWidgets,
    );
    final Text euroText = tester.widget<Text>(
      find.descendant(of: splashFinder, matching: find.text('EURO')),
    );
    expect(euroText.textDirection, TextDirection.ltr);

    // Complete 5s splash and cross-fade transition.
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pumpAndSettle();

    expect(find.byType(EuroSplashScreen), findsNothing);
    expect(find.byType(UnifiedAuthScreen), findsOneWidget);

    // Welcome screen checks: full-bleed ClipRRect logo, tightened spacing, 3 RTL role cards, guest CTA, footer.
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
    expect(find.text('أسعار الجملة، دفتر دين، وكاش باك خاص للورشات'), findsOneWidget);
    expect(find.text('مسوّق'), findsOneWidget);
    expect(find.text('عمولات ومبيعات مخصصة للمسوقين المعتمدين'), findsOneWidget);
    expect(find.text('عميل'), findsOneWidget);
    expect(find.text('تصفح وشراء قطع الغيار الأصلية بسهولة'), findsOneWidget);
    expect(find.byIcon(Icons.chevron_left_rounded), findsNWidgets(3));
    expect(find.text('متابعة كضيف — تصفح الكتالوج فقط'), findsOneWidget);
    expect(find.text('Euro Parts · قطع غيار السيارات الأوروبية'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('signed-in cold launch preloads Home data during 5s EuroSplashScreen and never replays splash on tab switches or resume', (WidgetTester tester) async {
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
    await tester.pump(const Duration(milliseconds: 2500));

    // Splash runs while background preload runs.
    expect(find.byType(EuroSplashScreen), findsOneWidget);
    expect(server.requestsTo('GET', '/api/parts'), hasLength(1));

    await tester.pump(const Duration(milliseconds: 2600));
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

    // Switching language rebuilds MaterialApp via displayVersion; splash must still not replay.
    await tester.tap(find.byIcon(Icons.how_to_reg_outlined));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('اللغة'), 300, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.text('English'));
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.byType(EuroSplashScreen), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
