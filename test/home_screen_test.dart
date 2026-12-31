import 'dart:convert';

import 'package:euro_cars/app.dart';
import 'package:euro_cars/core/session_store.dart';
import 'package:euro_cars/screens/account/account_screen.dart';
import 'package:euro_cars/screens/account/workshop_profile_screen.dart';
import 'package:euro_cars/screens/catalog/catalog_screen.dart';
import 'package:euro_cars/screens/home/home_screen.dart';
import 'package:euro_cars/screens/special/special_request_screen.dart';
import 'package:euro_cars/screens/splash/animated_splash_screen.dart';
import 'package:euro_cars/screens/workshops/workshops_screen.dart';
import 'package:euro_cars/widgets/panel.dart';
import 'package:euro_cars/widgets/verified_badges.dart';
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

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  if (find.byType(EuroSplashScreen).evaluate().isNotEmpty) {
    await tester.pump(const Duration(milliseconds: 2000));
  }
  await tester.pumpAndSettle();
}

List<Map<String, dynamic>> _fiveParts() {
  return <Map<String, dynamic>>[
    ...catalogJson(),
    <String, dynamic>{
      'id': 'p4',
      'name': 'شمعات إشعال',
      'brand': 'Volkswagen',
      'pn': 'VW-101',
      'price': 18,
      'stock': 8,
      'model': 'Golf',
      'years': '2020',
    },
    <String, dynamic>{
      'id': 'p5',
      'name': 'مصفاة هواء',
      'brand': 'Jaguar',
      'pn': 'JG-505',
      'price': 35,
      'stock': 4,
      'model': 'XF',
      'years': '2021',
    },
  ];
}

List<Map<String, dynamic>> _workshopsPayload() {
  return <Map<String, dynamic>>[
    <String, dynamic>{
      'id': 'w-low',
      'name': 'ورشة النخبة',
      'phone': '0981111111',
      'city': 'دمشق',
      'completedOrdersCount': 2,
      'pulledPartsCount': 5,
      'photos': <Object>[],
    },
    <String, dynamic>{
      'id': 'w-top',
      'name': 'ورشة القمة',
      'phone': '0982222222',
      'city': 'حلب',
      'completedOrdersCount': 14,
      'pulledPartsCount': 42,
      'photos': <Object>[],
    },
    <String, dynamic>{
      'id': 'w-mid',
      'name': 'ورشة الأمل',
      'phone': '0983333333',
      'city': 'حمص',
      'completedOrdersCount': 7,
      'pulledPartsCount': 19,
      'photos': <Object>[],
    },
  ];
}

FakeServer _signedInServer(Map<String, dynamic> account) {
  return FakeServer()
    ..reply('GET', '/api/parts', <String, dynamic>{'parts': _fiveParts()})
    ..reply('GET', '/api/workshops', <String, dynamic>{'workshops': _workshopsPayload()})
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

  testWidgets('home screen renders all 7 sections, brand logos, sorted workshops, and no redundant labels', (WidgetTester tester) async {
    _usePhoneScreen(tester);
    final Map<String, dynamic> account = workshopJson();
    final FakeServer server = _signedInServer(account);
    final MemoryStore store = MemoryStore(<String, String>{tokenKey: 'tok-1', userKey: jsonEncode(account)});
    await tester.pumpWidget(EuroApp(store: store, httpClient: server.client));
    await _settle(tester);

    // 1. Top header cleanup: logo, user pill, bell.
    expect(find.text('اليورو'), findsOneWidget);
    expect(find.textContaining('ورشة النور'), findsOneWidget);

    // 2. Hero search card tabs and search button.
    expect(find.text('اسم القطعة'), findsOneWidget);
    expect(find.text('رقم الشاصي'), findsOneWidget);
    expect(find.text('الموديل'), findsOneWidget);
    expect(find.text('بحث'), findsOneWidget);

    // First tab shows clear placeholder without truncation.
    final TextField partSearchField = tester.widget<TextField>(find.byType(TextField).first);
    expect(partSearchField.decoration?.hintText, 'اسم القطعة أو رقم القطعة');

    // Switching tabs updates placeholder / pickers dynamically.
    await tester.tap(find.text('رقم الشاصي'));
    await _settle(tester);
    expect(find.text('أدخل رقم الشاصيه (VIN) المكون من 17 خانة'), findsOneWidget);

    await tester.tap(find.text('الموديل'));
    await _settle(tester);
    expect(find.text('الماركة'), findsOneWidget);
    expect(find.text('الفئة'), findsOneWidget);
    expect(find.text('سنة الصنع'), findsOneWidget);
    expect(find.text('بحث عن المركبة'), findsOneWidget);

    // 3. 3-card swipeable hero carousel with EURO card background.
    expect(find.byType(PageView), findsOneWidget);
    expect(find.text('قطع غيار ألمانية'), findsOneWidget);
    expect(find.text('متجر اليورو'), findsOneWidget);
    expect(find.textContaining('توصيل مجاني لجميع المحافظات السورية'), findsOneWidget);

    // 4. 3x2 Brands grid (6 official logo images).
    expect(find.text('الماركات المتوفرة'), findsOneWidget);
    for (final String asset in <String>[
      'assets/images/brands/mercedes_benz.png',
      'assets/images/brands/bmw.png',
      'assets/images/brands/audi.png',
      'assets/images/brands/range_rover.png',
      'assets/images/brands/volkswagen.png',
      'assets/images/brands/jaguar.png',
    ]) {
      expect(
        find.byWidgetPredicate((Widget w) => w is Image && w.image is AssetImage && (w.image as AssetImage).assetName == asset),
        findsOneWidget,
        reason: 'missing brand asset $asset',
      );
    }

    Finder homeScrollable() => find.descendant(of: find.byType(HomeScreen), matching: find.byType(Scrollable)).first;

    // 5. Catalog preview (4 items, no redundant hint, split add-to-cart & instant buy buttons).
    await tester.scrollUntilVisible(find.text('مختارات متجر اليورو'), 300, scrollable: homeScrollable());
    expect(find.text('مختارات متجر اليورو'), findsOneWidget);
    expect(find.text('اضغط لعرض التفاصيل والتوافق'), findsNothing);
    expect(find.text('إضافة للسلة'), findsWidgets);
    expect(find.text('شراء'), findsWidgets);
    await tester.scrollUntilVisible(find.text('عرض المزيد').last, 300, scrollable: homeScrollable());
    expect(find.text('عرض المزيد'), findsNWidgets(2));

    // Add a part directly from the preview card -> switches to full-width stepper.
    await tester.ensureVisible(find.text('إضافة للسلة').first);
    await _settle(tester);
    await tester.tap(find.text('إضافة للسلة').first);
    await _settle(tester);
    expect(find.text('1'), findsWidgets);

    // 6. Workshops leaderboard sorted descending by pulledPartsCount with #1, #2, #3 badges.
    await tester.scrollUntilVisible(find.text('الورشات الأكثر شهرة'), 300, scrollable: homeScrollable());
    expect(find.text('الورشات الأكثر شهرة'), findsOneWidget);
    expect(find.text('#1'), findsOneWidget);
    expect(find.text('#2'), findsOneWidget);
    expect(find.text('#3'), findsOneWidget);
    expect(find.text('ورشة القمة'), findsOneWidget);
    expect(find.text('ورشة الأمل'), findsOneWidget);
    expect(find.text('ملف الورشة'), findsWidgets);

    // Verify descending order: #1 is left/start of #2 (in RTL, #1 has larger dx than #2).
    final double xTop = tester.getCenter(find.text('ورشة القمة')).dx;
    final double xMid = tester.getCenter(find.text('ورشة الأمل')).dx;
    expect(xTop, greaterThan(xMid));

    // 7. Bottom cards: Special Request & User Guide.
    await tester.scrollUntilVisible(find.text('ما لقيت القطعة؟'), 300, scrollable: homeScrollable());
    expect(find.text('ما لقيت القطعة؟'), findsOneWidget);
    expect(find.text('دليل المستخدم'), findsOneWidget);

    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('tapping a brand card opens CatalogScreen pre-filtered by that brand', (WidgetTester tester) async {
    _usePhoneScreen(tester);
    final Map<String, dynamic> account = workshopJson();
    final FakeServer server = _signedInServer(account);
    final MemoryStore store = MemoryStore(<String, String>{tokenKey: 'tok-1', userKey: jsonEncode(account)});
    await tester.pumpWidget(EuroApp(store: store, httpClient: server.client));
    await _settle(tester);

    final Finder homeScroll = find.descendant(of: find.byType(HomeScreen), matching: find.byType(Scrollable)).first;
    final Finder jaguarCard = find.bySemanticsLabel('Jaguar');
    await tester.scrollUntilVisible(find.text('مختارات متجر اليورو'), 200, scrollable: homeScroll);
    await tester.ensureVisible(jaguarCard);
    await _settle(tester);
    await tester.tap(jaguarCard);
    await _settle(tester);

    expect(find.byType(CatalogScreen), findsOneWidget);
    expect(
      find.descendant(of: find.byType(CatalogScreen), matching: find.text('مصفاة هواء')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byType(CatalogScreen), matching: find.text('فلتر زيت')),
      findsNothing,
    );

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('hero search, user pill, workshop profile, special request and user guide navigate cleanly', (WidgetTester tester) async {
    _usePhoneScreen(tester);
    final Map<String, dynamic> account = workshopJson();
    final FakeServer server = _signedInServer(account);
    final MemoryStore store = MemoryStore(<String, String>{tokenKey: 'tok-1', userKey: jsonEncode(account)});
    await tester.pumpWidget(EuroApp(store: store, httpClient: server.client));
    await _settle(tester);

    Finder homeScrollable() => find.descendant(of: find.byType(HomeScreen), matching: find.byType(Scrollable)).first;

    // Hero search navigates to filtered CatalogScreen.
    await tester.enterText(find.byType(TextField).first, 'Golf');
    await tester.tap(find.text('بحث'));
    await _settle(tester);
    expect(find.byType(CatalogScreen), findsOneWidget);
    expect(
      find.descendant(of: find.byType(CatalogScreen), matching: find.text('شمعات إشعال')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byType(CatalogScreen), matching: find.text('فلتر زيت')),
      findsNothing,
    );

    // Back to Home.
    await tester.tap(find.byType(BackButton));
    await _settle(tester);
    expect(find.byType(CatalogScreen), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);

    // Open Workshop Details from leaderboard.
    await tester.scrollUntilVisible(find.text('ما لقيت القطعة؟'), 300, scrollable: homeScrollable());
    await tester.ensureVisible(find.text('ملف الورشة').first);
    await tester.tap(find.text('ملف الورشة').first);
    await _settle(tester);
    expect(find.byType(WorkshopDetailsScreen), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await _settle(tester);

    // Open User Guide modal.
    await tester.scrollUntilVisible(find.text('دليل المستخدم'), 300, scrollable: homeScrollable());
    await tester.ensureVisible(find.text('دليل المستخدم'));
    await tester.tap(find.text('دليل المستخدم'));
    await _settle(tester);
    expect(find.text('خطوات سريعة لاستخدام تطبيق اليورو'), findsOneWidget);
    Navigator.of(tester.element(find.text('خطوات سريعة لاستخدام تطبيق اليورو'))).pop();
    await _settle(tester);

    // Open Special Request from highlighted bottom card.
    await tester.ensureVisible(find.text('ما لقيت القطعة؟'));
    await tester.tap(find.text('ما لقيت القطعة؟'));
    await _settle(tester);
    expect(find.byType(SpecialRequestScreen), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await _settle(tester);

    // Tap top header user pill to jump straight to Account ("حسابي").
    await tester.tap(find.textContaining('ورشة النور'));
    await _settle(tester);
    expect(find.text('إدارة بيانات حسابك وإعدادات التطبيق'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('UI/UX polish: 5-tab bar, compact workshop dashboard grid, transparent Workshops header, RTL phone alignment, and guest catalog CTA', (WidgetTester tester) async {
    _usePhoneScreen(tester);
    final Map<String, dynamic> account = workshopJson(debtLimit: 1000, debtBalance: 250);
    final FakeServer server = _signedInServer(account);
    final MemoryStore store = MemoryStore(<String, String>{tokenKey: 'tok-1', userKey: jsonEncode(account)});
    await tester.pumpWidget(EuroApp(store: store, httpClient: server.client));
    await _settle(tester);

    // 1. Bottom bar has 5 tabs, no حسابي, and الورشات instead of ورشات الصيانة.
    final NavigationBar nav = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(nav.destinations, hasLength(5));
    expect(find.descendant(of: find.byType(NavigationBar), matching: find.text('حسابي')), findsNothing);
    expect(find.descendant(of: find.byType(NavigationBar), matching: find.text('الورشات')), findsOneWidget);

    // 2. Workshop dashboard renders the 3 financial cards in one horizontal row above the fold.
    await tester.tap(find.text('لوحتي').last);
    await _settle(tester);
    expect(find.text('رصيد الكاش باك'), findsOneWidget);
    expect(find.text('الدين المستحق'), findsOneWidget);
    expect(find.text('سقف دفتر الدين'), findsOneWidget);
    final double yCashback = tester.getCenter(find.text('رصيد الكاش باك')).dy;
    final double yDebt = tester.getCenter(find.text('الدين المستحق')).dy;
    final double yLimit = tester.getCenter(find.text('سقف دفتر الدين')).dy;
    expect((yCashback - yDebt).abs(), lessThan(8));
    expect((yDebt - yLimit).abs(), lessThan(8));

    // 3. Workshops screen uses transparent TabHeader (no AppBar block) with Bold 24px title.
    await tester.tap(find.text('الورشات').last);
    await _settle(tester);
    expect(find.byType(AppBar), findsNothing);
    final Text workshopsTitle = tester.widget<Text>(find.text('ورشات الصيانة'));
    expect(workshopsTitle.style?.fontSize, 24);
    expect(workshopsTitle.style?.fontWeight, FontWeight.w700);

    // 4. Profile screen aligns phone number right-aligned next to its icon (same right edge as city).
    await tester.tap(find.byIcon(Icons.how_to_reg_outlined));
    await _settle(tester);
    final double phoneRight = tester.getTopRight(find.text('0982026134')).dx;
    final double cityRight = tester.getTopRight(find.text('حلب')).dx;
    expect((phoneRight - cityRight).abs(), lessThan(4));

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('guest tapping primary CTA on full catalog card opens login flow', (WidgetTester tester) async {
    _usePhoneScreen(tester);
    final FakeServer server = FakeServer()
      ..reply('GET', '/api/parts', <String, dynamic>{'parts': _fiveParts()})
      ..reply('GET', '/api/workshops', <String, dynamic>{'workshops': <Object>[]});
    await tester.pumpWidget(EuroApp(store: MemoryStore(<String, String>{'euro_intro_seen_v1': '1'}), httpClient: server.client));
    await _settle(tester);

    await tester.tap(find.text('متابعة كضيف — تصفح متجر اليورو فقط'));
    await _settle(tester);

    await tester.tap(find.text('متجر اليورو'));
    await _settle(tester);

    expect(find.byType(CatalogScreen), findsOneWidget);
    expect(find.text('متجر اليورو'), findsOneWidget);
    expect(find.text('اضغط لعرض التفاصيل والتوافق'), findsNothing);
    expect(find.text('تسجيل الدخول للشراء'), findsNothing);

    await tester.tap(find.descendant(of: find.byType(CatalogScreen), matching: find.text('إضافة للسلة')).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('أهلاً بك في Euro Parts'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('model tab linked pickers support search, manual entry, brand reset, and 3-card carousel swiping', (WidgetTester tester) async {
    _usePhoneScreen(tester);
    final Map<String, dynamic> account = workshopJson();
    final FakeServer server = _signedInServer(account);
    final MemoryStore store = MemoryStore(<String, String>{tokenKey: 'tok-1', userKey: jsonEncode(account)});
    await tester.pumpWidget(EuroApp(store: store, httpClient: server.client));
    await _settle(tester);

    // Swipe carousel to Card 2 (VIN Guide) and Card 3 (Marketer 2% sales commission).
    final Finder pageView = find.byType(PageView);
    await tester.drag(pageView, const Offset(350, 0));
    await _settle(tester);
    expect(find.text('دليل رقم الشاصي (VIN)'), findsOneWidget);
    expect(find.text('مسح أو إدخال الشاصي'), findsOneWidget);

    await tester.drag(pageView, const Offset(350, 0));
    await _settle(tester);
    expect(find.text('ميزات تطبيق اليورو'), findsOneWidget);
    expect(
      find.text('عمولة 2% للمسوّقين على المبيعات، كاش باك للورشات حتى 15%، وتوفير طلبات القطع الخاصة.'),
      findsOneWidget,
    );
    expect(find.text('اطلب قطعة خاصة'), findsNothing);

    // Switch to Model tab and test linked pickers + brand reset + manual entry.
    await tester.tap(find.text('الموديل'));
    await _settle(tester);

    // Pick Brand: BMW
    await tester.tap(find.text('اختر الماركة...'));
    await _settle(tester);
    await tester.tap(find.text('BMW').last);
    await _settle(tester);
    expect(find.text('BMW'), findsWidgets);

    // Pick Model: X5
    await tester.tap(find.text('اختر الفئة أو الموديل...'));
    await _settle(tester);
    await tester.enterText(find.byType(TextField).last, 'X5');
    await _settle(tester);
    await tester.tap(find.text('X5').last);
    await _settle(tester);
    expect(find.text('X5'), findsOneWidget);

    // Change Brand to Volkswagen -> should reset X5 back to placeholder.
    await tester.tap(find.text('الماركة'));
    await _settle(tester);
    await tester.tap(find.text('Volkswagen').last);
    await _settle(tester);
    expect(find.text('X5'), findsNothing);
    expect(find.text('اختر الفئة أو الموديل...'), findsOneWidget);

    // Pick Model: Golf
    await tester.tap(find.text('اختر الفئة أو الموديل...'));
    await _settle(tester);
    await tester.tap(find.text('Golf').last);
    await _settle(tester);

    // Manual entry in Year picker: 2020
    await tester.tap(find.text('اختر سنة الصنع...'));
    await _settle(tester);
    await tester.enterText(find.byType(TextField).last, '2020');
    await _settle(tester);
    await tester.tap(find.text('2020').last);
    await _settle(tester);

    // Submit vehicle search -> CatalogScreen filtered to Volkswagen Golf 2020.
    await tester.tap(find.text('بحث عن المركبة'));
    await _settle(tester);
    expect(find.byType(CatalogScreen), findsOneWidget);
    expect(
      find.descendant(of: find.byType(CatalogScreen), matching: find.text('شمعات إشعال')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byType(CatalogScreen), matching: find.text('فلتر زيت')),
      findsNothing,
    );

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('product card buy button adds part and jumps straight to cart', (WidgetTester tester) async {
    _usePhoneScreen(tester);
    final Map<String, dynamic> account = <String, dynamic>{
      ...workshopJson(),
      'role': 'customer',
      'id': 'c-1',
    };
    final FakeServer server = _signedInServer(account)
      ..reply('GET', '/api/account/addresses', <String, dynamic>{
        'addresses': <Object>[
          <String, dynamic>{'id': 'addr-1', 'label': 'المنزل', 'governorate': 'دمشق', 'area': 'المزة'},
        ],
      });
    final MemoryStore store = MemoryStore(<String, String>{tokenKey: 'tok-1', userKey: jsonEncode(account)});
    await tester.pumpWidget(EuroApp(store: store, httpClient: server.client));
    await _settle(tester);

    // Open pushed CatalogScreen via hero CTA button, then tap "شراء" on the first part.
    await tester.tap(find.text('متجر اليورو'));
    await _settle(tester);
    expect(find.byType(CatalogScreen), findsOneWidget);

    await tester.tap(find.descendant(of: find.byType(CatalogScreen), matching: find.text('شراء')).first);
    await _settle(tester);

    expect(find.byType(CatalogScreen), findsNothing);
    expect(find.text('طريقة الدفع'), findsOneWidget);
    expect(find.text('إجمالي الطلب'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('floating liquid glass welcome banner shows once on first HomeScreen visit and auto-dismisses cleanly', (WidgetTester tester) async {
    _usePhoneScreen(tester);
    final Map<String, dynamic> account = workshopJson();
    final FakeServer server = _signedInServer(account);
    final MemoryStore store = MemoryStore(<String, String>{tokenKey: 'tok-1', userKey: jsonEncode(account)});
    await tester.pumpWidget(EuroApp(store: store, httpClient: server.client));
    await _settle(tester);

    const String bannerText = 'أهلاً بك في اليورو — توصيل مجاني لكل المحافظات';
    expect(find.text(bannerText), findsOneWidget);
    expect(find.byType(BackdropFilter), findsWidgets);
    expect(await store.read(HomeScreen.welcomeGlassBannerSeenKey), '1');

    // Wait past the 3.2s display duration + 340ms reverse animation.
    await tester.pump(const Duration(milliseconds: 3300));
    await tester.pumpAndSettle();
    expect(find.text(bannerText), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();

    // Second launch with the same store must not show the welcome banner again.
    await tester.pumpWidget(EuroApp(store: store, httpClient: _signedInServer(account).client));
    await _settle(tester);
    expect(find.text(bannerText), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('staggered Home entrance runs smoothly on cold launch (~1200ms) and does not replay on tab switch', (WidgetTester tester) async {
    _usePhoneScreen(tester);
    HomeScreen.resetColdLaunchEntranceForTest();
    final Map<String, dynamic> account = workshopJson();
    final FakeServer server = _signedInServer(account);
    final MemoryStore store = MemoryStore(<String, String>{
      tokenKey: 'tok-1',
      userKey: jsonEncode(account),
      HomeScreen.welcomeGlassBannerSeenKey: '1',
    });

    await tester.pumpWidget(EuroApp(store: store, httpClient: server.client));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1700));
    await tester.pump(const Duration(milliseconds: 150));

    expect(find.byType(HomeScreen), findsOneWidget);
    // Mid-way through the 1200ms entrance, Brands section is staggered behind Search card.
    final List<Opacity> initialOpacities = tester.widgetList<Opacity>(
      find.descendant(of: find.byType(HomeScreen), matching: find.byType(Opacity)),
    ).toList();
    expect(initialOpacities, isNotEmpty);

    await tester.pump(const Duration(milliseconds: 1400));
    await tester.pumpAndSettle();

    // All staggered sections reach full opacity 1.0.
    for (final Opacity o in tester.widgetList<Opacity>(
      find.descendant(of: find.byType(HomeScreen), matching: find.byType(Opacity)),
    )) {
      expect(o.opacity, 1.0);
    }

    // Switching tabs and returning to Home must not reset opacity back to 0.
    await tester.tap(find.text('السلة').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('الرئيسية').last);
    await tester.pump();

    for (final Opacity o in tester.widgetList<Opacity>(
      find.descendant(of: find.byType(HomeScreen), matching: find.byType(Opacity)),
    )) {
      expect(o.opacity, 1.0);
    }

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('workshop blue commercial & top-5 yellow badges render side by side in Home, Workshops directory, Details, and Profile', (WidgetTester tester) async {
    _usePhoneScreen(tester);
    HomeScreen.resetColdLaunchEntranceForTest();
    final Map<String, dynamic> account = workshopJson();
    final List<Map<String, dynamic>> rankedWorkshops = <Map<String, dynamic>>[
      <String, dynamic>{'id': 'w-1', 'name': 'ورشة الأولى', 'phone': '0981000001', 'city': 'دمشق', 'pulledPartsCount': 90, 'completedOrdersCount': 12, 'isCommercialVerified': true, 'photos': <Object>[]},
      <String, dynamic>{'id': 'w-2', 'name': 'ورشة الثانية', 'phone': '0981000002', 'city': 'حلب', 'pulledPartsCount': 70, 'completedOrdersCount': 10, 'isCommercialVerified': false, 'photos': <Object>[]},
      <String, dynamic>{'id': 'w-3', 'name': 'ورشة الثالثة', 'phone': '0981000003', 'city': 'حمص', 'pulledPartsCount': 50, 'completedOrdersCount': 8, 'isCommercialVerified': false, 'photos': <Object>[]},
      <String, dynamic>{'id': 'w-4', 'name': 'ورشة الرابعة', 'phone': '0981000004', 'city': 'اللاذقية', 'pulledPartsCount': 30, 'completedOrdersCount': 6, 'isCommercialVerified': false, 'photos': <Object>[]},
      <String, dynamic>{'id': 'w-5', 'name': 'ورشة الخامسة', 'phone': '0981000005', 'city': 'طرطوس', 'pulledPartsCount': 20, 'completedOrdersCount': 4, 'isCommercialVerified': false, 'photos': <Object>[]},
      <String, dynamic>{'id': 'w-6', 'name': 'ورشة السادسة', 'phone': '0981000006', 'city': 'حماة', 'pulledPartsCount': 5, 'completedOrdersCount': 2, 'isCommercialVerified': true, 'photos': <Object>[]},
      <String, dynamic>{'id': 'w-7', 'name': 'ورشة السابعة', 'phone': '0981000007', 'city': 'درعا', 'pulledPartsCount': 0, 'completedOrdersCount': 0, 'isCommercialVerified': false, 'photos': <Object>[]},
    ];
    final FakeServer server = _signedInServer(account)
      ..reply('GET', '/api/workshops', <String, dynamic>{'workshops': rankedWorkshops})
      ..reply('GET', '/api/workshop/profile', <String, dynamic>{
        'profile': <String, dynamic>{
          'id': account['id'],
          'name': 'ورشة النور',
          'city': 'حمص',
          'specs': <String>['Mercedes-Benz'],
          'is_commercial_verified': true,
          'is_top_workshop': true,
          'photos': <Object>[],
        },
      });
    final MemoryStore store = MemoryStore(<String, String>{
      tokenKey: 'tok-1',
      userKey: jsonEncode(account),
      HomeScreen.welcomeGlassBannerSeenKey: '1',
    });

    await tester.pumpWidget(EuroApp(store: store, httpClient: server.client));
    await _settle(tester);

    // 1. Home Screen "الورشات الأكثر شهرة": #1 has BOTH blue + gold side-by-side.
    final Finder homeScroll = find.descendant(of: find.byType(HomeScreen), matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(find.text('الورشات الأكثر شهرة'), 300, scrollable: homeScroll);
    expect(find.text('الورشات الأكثر شهرة'), findsOneWidget);

    final Finder firstHomeCard = find.ancestor(of: find.text('ورشة الأولى'), matching: find.byType(Panel)).first;
    expect(
      find.descendant(of: firstHomeCard, matching: find.byKey(const ValueKey<String>('workshop_blue_verified_badge'))),
      findsOneWidget,
    );
    expect(
      find.descendant(of: firstHomeCard, matching: find.byKey(const ValueKey<String>('workshop_gold_verified_badge'))),
      findsOneWidget,
    );

    // 2. Workshops Directory Screen ("ورشات الصيانة"): check Top-5 gold, #6 blue-only, #7 none.
    await tester.tap(find.text('الورشات').last);
    await _settle(tester);

    final Finder dirScroll = find.descendant(of: find.byType(WorkshopsScreen), matching: find.byType(Scrollable)).first;
    final Finder card1 = find.ancestor(of: find.text('ورشة الأولى'), matching: find.byType(WorkshopDirectoryItemCard));
    expect(
      find.descendant(of: card1, matching: find.byKey(const ValueKey<String>('workshop_blue_verified_badge'))),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card1, matching: find.byKey(const ValueKey<String>('workshop_gold_verified_badge'))),
      findsOneWidget,
    );

    await tester.scrollUntilVisible(find.text('ورشة السادسة'), 250, scrollable: dirScroll);
    final Finder card6 = find.ancestor(of: find.text('ورشة السادسة'), matching: find.byType(WorkshopDirectoryItemCard));
    expect(
      find.descendant(of: card6, matching: find.byKey(const ValueKey<String>('workshop_blue_verified_badge'))),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card6, matching: find.byKey(const ValueKey<String>('workshop_gold_verified_badge'))),
      findsNothing,
    );

    await tester.scrollUntilVisible(find.text('ورشة السابعة'), 250, scrollable: dirScroll);
    final Finder card7 = find.ancestor(of: find.text('ورشة السابعة'), matching: find.byType(WorkshopDirectoryItemCard));
    expect(find.descendant(of: card7, matching: find.byType(VerifiedSealBadge)), findsNothing);

    // Public Workshop Details / Profile ("تفاصيل الورشة"): opens #1 and shows both seals.
    await tester.scrollUntilVisible(find.text('ورشة الأولى'), -250, scrollable: dirScroll);
    await tester.tap(find.descendant(of: card1, matching: find.text('تفاصيل الورشة')));
    await _settle(tester);
    expect(find.byType(WorkshopDetailsScreen), findsOneWidget);
    expect(
      find.descendant(of: find.byType(WorkshopDetailsScreen), matching: find.byKey(const ValueKey<String>('workshop_blue_verified_badge'))),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byType(WorkshopDetailsScreen), matching: find.byKey(const ValueKey<String>('workshop_gold_verified_badge'))),
      findsOneWidget,
    );
    Navigator.of(tester.element(find.byType(WorkshopDetailsScreen))).pop();
    await _settle(tester);

    // 3. Own Workshop Profile Screen ("ملف الورشة"): shows both seals + status chips.
    await tester.tap(find.text('الرئيسية').last);
    await _settle(tester);
    await tester.tap(find.byIcon(Icons.how_to_reg_outlined));
    await _settle(tester);
    final Finder accountScroll = find.descendant(
      of: find.byType(AccountScreen),
      matching: find.byType(Scrollable),
    ).first;
    final Finder profileEntry = find.descendant(
      of: find.byType(AccountScreen),
      matching: find.text('ملف الورشة'),
    );
    await tester.scrollUntilVisible(profileEntry, 250, scrollable: accountScroll);
    await tester.tap(profileEntry);
    await _settle(tester);

    expect(find.byType(WorkshopProfileScreen), findsOneWidget);
    expect(
      find.descendant(of: find.byType(WorkshopProfileScreen), matching: find.byKey(const ValueKey<String>('workshop_blue_verified_badge'))),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byType(WorkshopProfileScreen), matching: find.byKey(const ValueKey<String>('workshop_gold_verified_badge'))),
      findsOneWidget,
    );
    expect(find.text('موثّق بالسجل التجاري'), findsOneWidget);
    expect(find.text('من أكثر 5 ورشات سحباً'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
