// Widget tests: the whole app is started with an in-memory store and a scripted server, so nothing touches the
// device keystore or the network.

import 'dart:convert';

import 'package:euro_cars/app.dart';
import 'package:euro_cars/core/session_store.dart';
import 'package:euro_cars/screens/account/account_data_screen.dart' show AccountDataScreen;
import 'package:euro_cars/screens/splash/animated_splash_screen.dart' show EuroSplashScreen;
import 'package:euro_cars/screens/workshops/workshops_screen.dart' show WorkshopDirectoryItem;
import 'package:euro_cars/widgets/inputs.dart' show PrimaryButton, SecondaryButton;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'support/fake_server.dart';
import 'support/fixtures.dart';
import 'support/memory_store.dart';

/// Loads the bundled Arabic font so text has realistic widths (the test engine otherwise draws every glyph as a
/// full-width square, which makes rows overflow that are fine on a phone).
Future<void> loadAppFont() async {
  try {
    final FontLoader loader = FontLoader('Tajawal');
    for (final String name in <String>['Regular', 'Medium', 'Bold', 'ExtraBold', 'Black']) {
      loader.addFont(rootBundle.load('assets/fonts/Tajawal-$name.ttf'));
    }
    await loader.load();
  } catch (_) {
    // Without the font the test still runs with the default test font.
  }
}

/// A phone-sized screen.
void usePhoneScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2160);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
}

Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 450));
}

/// Pumps the app through the EuroSplashScreen video/fallback and its cross-fade transition.
Future<void> launchApp(
  WidgetTester tester, {
  required SessionStore store,
  required http.Client httpClient,
}) async {
  await tester.pumpWidget(EuroApp(store: store, httpClient: httpClient));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 2000));
  await tester.pump(const Duration(milliseconds: 700));
}

Future<void> chooseAccountType(WidgetTester tester, {String role = 'workshop'}) async {
  final String label = switch (role) {
    'marketer' => 'مسوّق',
    'customer' => 'عميل',
    _ => 'شركة / ورشة',
  };
  await tester.tap(find.text(label).first);
  await settle(tester);
}

Future<void> openLoginFromRegistration(WidgetTester tester, {String role = 'workshop'}) async {
  await chooseAccountType(tester, role: role);
  final Finder loginLink = find.text('لديك حساب؟ تسجيل الدخول');
  await tester.ensureVisible(loginLink);
  await tester.tap(loginLink);
  await settle(tester);
}
void main() {
  setUpAll(loadAppFont);

  test('workshop directory model reads the separate avatar URL', () {
    final WorkshopDirectoryItem workshop = WorkshopDirectoryItem.fromJson(<String, dynamic>{
      'id': 'workshop-avatar-test',
      'name': 'ورشة الصورة',
      'phone': '0982026134',
      'whatsappPhone': '0982026134',
      'avatarUrl': 'https://example.test/workshop-avatar.jpg',
      'city': 'حمص',
      'specs': <String>['BMW'],
      'photos': <Object>[],
    });
    expect(workshop.avatarUrl, 'https://example.test/workshop-avatar.jpg');
    expect(workshop.photos, isEmpty);
  });

  group('first launch onboarding', () {
    testWidgets('shows four intro pages and skip opens authentication', (WidgetTester tester) async {
      usePhoneScreen(tester);
      final MemoryStore store = MemoryStore();
      await launchApp(tester, store: store, httpClient: FakeServer().client);

      expect(find.text('كل القطع بمكان واحد'), findsOneWidget);
      expect(find.text('التالي'), findsOneWidget);
      expect(find.text('تخطي'), findsOneWidget);

      await tester.tap(find.text('التالي'));
      await settle(tester);
      expect(find.text('نتائج أدق لسيارتك'), findsOneWidget);

      await tester.tap(find.text('تخطي'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      expect(find.text('أهلاً بك في Euro Parts'), findsOneWidget);
      expect(await store.read('euro_intro_seen_v1'), '1');
    });
  });

  group('signed out', () {
    testWidgets('shows the splash while launching, then transitions to the welcome screen', (WidgetTester tester) async {
      usePhoneScreen(tester);
      await tester.pumpWidget(EuroApp(store: MemoryStore(<String, String>{'euro_intro_seen_v1': '1'}), httpClient: FakeServer().client));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(EuroSplashScreen), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 1600));
      await tester.pump(const Duration(milliseconds: 700));

      expect(find.byType(EuroSplashScreen), findsNothing);
      expect(find.text('أهلاً بك في Euro Parts'), findsOneWidget);
      expect(find.text('اختر نوع حسابك للمتابعة'), findsOneWidget);
      expect(find.text('متابعة كضيف — تصفح متجر اليورو فقط'), findsOneWidget);
    });

    testWidgets('welcome screen uses the original EURO icon above the English app name', (WidgetTester tester) async {
      usePhoneScreen(tester);
      await launchApp(tester, store: MemoryStore(<String, String>{'euro_intro_seen_v1': '1'}), httpClient: FakeServer().client);

      expect(find.byWidgetPredicate((Widget widget) =>
        widget is Image && widget.image is AssetImage &&
        (widget.image as AssetImage).assetName == 'branding/icon_1024.png'), findsOneWidget);
      expect(find.text('EURO PARTS'), findsOneWidget);
      expect(find.text('اختر نوع حسابك للمتابعة'), findsOneWidget);
    });

    testWidgets('independent customer login uses phone/password or Google without requiring a phone', (WidgetTester tester) async {
      usePhoneScreen(tester);
      await launchApp(tester, store: MemoryStore(<String, String>{'euro_intro_seen_v1': '1'}), httpClient: FakeServer().client);

      await openLoginFromRegistration(tester, role: 'customer');

      expect(find.textContaining('باستخدام Google'), findsOneWidget);
      expect(find.text('رقم الهاتف'), findsOneWidget);
      expect(find.text('كلمة المرور'), findsOneWidget);
      expect(find.text('رمز التحقق SMS'), findsNothing);
      expect(find.text('البريد الإلكتروني'), findsNothing);
      expect(find.text('تسجيل الدخول'), findsOneWidget);
    });

    testWidgets('independent customer registration does not require a phone or SMS code', (WidgetTester tester) async {
      usePhoneScreen(tester);
      await launchApp(tester, store: MemoryStore(<String, String>{'euro_intro_seen_v1': '1'}), httpClient: FakeServer().client);

      await chooseAccountType(tester, role: 'customer');

      expect(find.text('اسمك الكامل'), findsOneWidget);
      expect(find.text('أدخل اسمك الكامل أولاً، ثم تابع إنشاء حسابك باستخدام Google.'), findsOneWidget);
      expect(find.text('المتابعة باستخدام'), findsOneWidget);
      expect(find.text('أو'), findsNothing);
      expect(find.text('البريد الإلكتروني'), findsNothing);
      expect(find.text('رقم الهاتف'), findsNothing);
      expect(find.text('رمز التحقق SMS'), findsNothing);
      expect(find.text('السجل التجاري / ترخيص الورشة (اختياري)'), findsNothing);
      expect(find.text('اختصاص الورشة / الماركات'), findsNothing);
    });

    testWidgets('registration keeps the account type selected on the welcome screen', (WidgetTester tester) async {
      usePhoneScreen(tester);
      await launchApp(tester, store: MemoryStore(<String, String>{'euro_intro_seen_v1': '1'}), httpClient: FakeServer().client);

      await chooseAccountType(tester);

      expect(find.text('نوع الحساب: شركة / ورشة'), findsOneWidget);
      expect(find.text('حساب ورشة / شركة'), findsNothing);
      expect(find.text('حساب مسوّق'), findsNothing);
      expect(find.text('زبون مستقل'), findsNothing);

      expect(find.text('العودة للبداية'), findsNothing);
      final Finder topBack = find.byIcon(Icons.arrow_back_ios_new_rounded);
      expect(topBack, findsOneWidget);
      await tester.tap(topBack);
      await settle(tester);
      expect(find.text('اختر نوع حسابك للمتابعة'), findsOneWidget);
    });

    testWidgets('an empty form is rejected before any request is sent', (WidgetTester tester) async {
      usePhoneScreen(tester);
      final FakeServer server = FakeServer();
      await launchApp(tester, store: MemoryStore(<String, String>{'euro_intro_seen_v1': '1'}), httpClient: server.client);

      await openLoginFromRegistration(tester);

      await tester.ensureVisible(find.text('تسجيل الدخول').last);
      await tester.tap(find.text('تسجيل الدخول').last);
      await settle(tester);

      expect(find.text('أدخل رقم الهاتف وكلمة المرور القديمة.'), findsOneWidget);
      expect(server.requests, isEmpty);
    });

    testWidgets('a wrong password shows the Arabic message from the server', (WidgetTester tester) async {
      usePhoneScreen(tester);
      final FakeServer server = FakeServer()
        ..reply('POST', '/api/auth', <String, dynamic>{'error': 'بيانات الدخول غير صحيحة'}, 401);
      await launchApp(tester, store: MemoryStore(<String, String>{'euro_intro_seen_v1': '1'}), httpClient: server.client);

      await openLoginFromRegistration(tester);
      await tester.enterText(find.byType(TextField).at(0), '0982026134');
      await tester.enterText(find.byType(TextField).at(1), 'wrong-password');
      await tester.ensureVisible(find.text('تسجيل الدخول').last);
      await tester.tap(find.text('تسجيل الدخول').last);
      await settle(tester);

      expect(find.text('بيانات الدخول غير صحيحة'), findsOneWidget);
      expect(server.requestsTo('POST', '/api/auth'), hasLength(1));
      final Map<String, dynamic> sent = jsonDecode(utf8.decode(server.requestsTo('POST', '/api/auth').single.bodyBytes)) as Map<String, dynamic>;
      expect(sent['role'], 'workshop');
    });

    testWidgets('forgot password opens the SMS recovery page and asks for the number first', (WidgetTester tester) async {
      usePhoneScreen(tester);
      final FakeServer server = FakeServer();
      await launchApp(tester, store: MemoryStore(<String, String>{'euro_intro_seen_v1': '1'}), httpClient: server.client);

      await openLoginFromRegistration(tester);
      await tester.ensureVisible(find.text('نسيت كلمة المرور؟'));
      await tester.tap(find.text('نسيت كلمة المرور؟'));
      await settle(tester);

      expect(find.text('استعادة كلمة المرور'), findsOneWidget);
      expect(find.text('إرسال رمز التحقق'), findsOneWidget);

      // A too short number is refused on the device; nothing is sent.
      await tester.tap(find.text('إرسال رمز التحقق'));
      await settle(tester);
      expect(find.text('أدخل رقم الموبايل المسجل في حسابك.'), findsOneWidget);
      expect(server.requests, isEmpty);
    });

    testWidgets('the registration screen opens from the sign-in screen', (WidgetTester tester) async {
      usePhoneScreen(tester);
      await launchApp(tester, store: MemoryStore(<String, String>{'euro_intro_seen_v1': '1'}), httpClient: FakeServer().client);

      await chooseAccountType(tester);
      final Finder loginLink = find.text('لديك حساب؟ تسجيل الدخول');
      await tester.ensureVisible(loginLink);
      await tester.tap(loginLink);
      await settle(tester);
      await tester.tap(find.text('ليس لديك حساب؟ إنشاء حساب جديد'));
      await settle(tester);

      expect(find.text('اختصاص الورشة / الماركات'), findsOneWidget);
      expect(find.text('السجل التجاري / ترخيص الورشة (اختياري)'), findsOneWidget);
    });
  });

  group('guest catalog', () {
    testWidgets('guest can browse parts on the redesigned home screen without account tabs or purchase actions', (WidgetTester tester) async {
      usePhoneScreen(tester);
      final FakeServer server = FakeServer()
        ..reply('GET', '/api/parts', <String, dynamic>{'parts': catalogJson()})
        ..reply('GET', '/api/workshops', <String, dynamic>{'workshops': <Object>[]});
      await launchApp(tester, store: MemoryStore(<String, String>{'euro_intro_seen_v1': '1'}), httpClient: server.client);

      await tester.tap(find.text('متابعة كضيف — تصفح متجر اليورو فقط'));
      await settle(tester);

      expect(find.text('متجر اليورو'), findsOneWidget);
      expect(find.text('الماركات المتوفرة'), findsOneWidget);
      expect(find.text('السلة'), findsNothing);
      expect(find.text('طلباتي'), findsNothing);
      expect(find.text('لوحتي'), findsNothing);
      await tester.scrollUntilVisible(find.text('مختارات متجر اليورو'), 300, scrollable: find.byType(Scrollable).first);
      expect(find.text('مختارات متجر اليورو'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('فلتر زيت'), 300, scrollable: find.byType(Scrollable).first);
      expect(find.text('فلتر زيت'), findsWidgets);
      expect(find.text('إضافة للسلة'), findsWidgets);
      expect(find.text('شراء'), findsWidgets);
      expect(find.text('تسجيل الدخول للشراء'), findsNothing);
      expect(find.text('اضغط لعرض التفاصيل والتوافق'), findsNothing);
      expect(server.requestsTo('GET', '/api/parts'), hasLength(1));
      expect(server.requests.where((request) => request.method != 'GET'), isEmpty);

      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('signed in', () {
    FakeServer serverFor(Map<String, dynamic> account) {
      return FakeServer()
        ..reply('GET', '/api/parts', <String, dynamic>{'parts': catalogJson()})
        ..reply('GET', '/api/workshops', <String, dynamic>{'workshops': <Object>[]})
        ..reply('GET', '/api/account/avatar', <String, dynamic>{'error': 'no photo'}, 404)
        ..reply('GET', '/api/auth', <String, dynamic>{'user': account})
        ..reply('GET', '/api/orders', <String, dynamic>{'orders': <Object>[]})
        ..reply('GET', '/api/special-requests', <String, dynamic>{'requests': <Object>[]})
        ..reply('GET', '/api/workshop/dashboard', <String, dynamic>{
          'user': account,
          'orders': <Object>[],
          'ledger': <Object>[],
        })
        ..reply('GET', '/api/marketer/dashboard', <String, dynamic>{
          'marketer': <String, dynamic>{
            'name': 'مسوّق الشمال',
            'code': 'MK-1A2B3C',
            'referralUrl': 'https://example.test/login?ref=MK-1A2B3C&sig=abc',
          },
          'workshops': 0,
          'commissions': <String, dynamic>{'available': 0, 'held': 0, 'paid': 0, 'total': 0},
        });
    }

    Future<void> openEveryTab(WidgetTester tester) async {
      for (final String label in <String>['السلة', 'طلباتي', 'لوحتي', 'الورشات', 'الرئيسية']) {
        await tester.tap(find.text(label).last);
        await settle(tester);
        expect(tester.takeException(), isNull, reason: 'tab $label');
      }
    }

    testWidgets('the account tab offers settings, the four pages and the deletion option', (WidgetTester tester) async {
      usePhoneScreen(tester);
      final Map<String, dynamic> account = workshopJson();
      final FakeServer server = serverFor(account);
      final MemoryStore store = MemoryStore(<String, String>{tokenKey: 'tok-1', userKey: jsonEncode(account)});
      await launchApp(tester, store: store, httpClient: server.client);

      await tester.tap(find.byIcon(Icons.how_to_reg_outlined));
      await settle(tester);

      for (final String title in <String>['العملة', 'اللغة', 'بيانات الحساب', 'عناويني', 'مركباتي']) {
        await tester.scrollUntilVisible(find.text(title), 300, scrollable: find.byType(Scrollable).first);
        expect(find.text(title), findsOneWidget, reason: title);
      }
      for (final String title in <String>['عن EURO', 'حذف الحساب']) {
        await tester.scrollUntilVisible(find.text(title), 300, scrollable: find.byType(Scrollable).first);
        expect(find.text(title), findsOneWidget, reason: title);
      }
      expect(find.text('طلباتي النشطة'), findsNothing);
      expect(find.text('طلباتي السابقة'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
    });

    for (final Map<String, dynamic> account in <Map<String, dynamic>>[workshopJson(), marketerJson()]) {
      final String role = account['role'] as String;

      testWidgets('a saved $role session opens the app with the catalog and every tab', (WidgetTester tester) async {
        usePhoneScreen(tester);
        final FakeServer server = serverFor(account);
        final MemoryStore store = MemoryStore(<String, String>{
          tokenKey: 'tok-1',
          userKey: jsonEncode(account),
        });
        await launchApp(tester, store: store, httpClient: server.client);

        expect(find.byType(NavigationBar), findsOneWidget);
        expect(
          find.descendant(of: find.byType(NavigationBar), matching: find.text('حسابي')),
          findsNothing,
        );
        for (final String label in <String>['الرئيسية', 'السلة', 'طلباتي', 'لوحتي', 'الورشات']) {
          expect(find.text(label), findsWidgets, reason: label);
        }
        await tester.scrollUntilVisible(find.text('مختارات متجر اليورو'), 300, scrollable: find.byType(Scrollable).first);
        await tester.scrollUntilVisible(find.text('فلتر زيت'), 300, scrollable: find.byType(Scrollable).first);
        expect(find.text('فلتر زيت'), findsWidgets);

        await openEveryTab(tester);

        // Leave the tree so the app releases its listeners and HTTP client.
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }

    testWidgets('workshop directory opens a full details page from each card', (WidgetTester tester) async {
      usePhoneScreen(tester);
      final Map<String, dynamic> account = workshopJson();
      final FakeServer server = serverFor(account)
        ..reply('GET', '/api/workshops', <String, dynamic>{
          'workshops': <Object>[
            <String, dynamic>{
              'id': 'workshop-1',
              'name': 'ورشة تجريبية',
              'phone': '0982026134',
              'whatsappPhone': '0982026134',
              'city': 'حمص',
              'specs': <String>['BMW', 'Mercedes-Benz'],
              'description': 'صيانة وإصلاح السيارات الألمانية',
              'area': 'الإنشاءات',
              'address': 'شارع الحضارة',
              'workingHours': 'يومياً من 9 صباحاً حتى 6 مساءً',
              'photos': <Object>[],
            },
          ],
        });
      final MemoryStore store = MemoryStore(<String, String>{tokenKey: 'tok-1', userKey: jsonEncode(account)});
      await launchApp(tester, store: store, httpClient: server.client);

      await tester.tap(find.text('الورشات').last);
      await settle(tester);
      expect(find.text('ورشات الصيانة'), findsOneWidget);
      expect(find.text('ورشة تجريبية'), findsOneWidget);
      expect(find.text('تفاصيل الورشة'), findsOneWidget);

      // The directory card is intentionally compact; detailed information stays on the details page.
      expect(find.text('صيانة وإصلاح السيارات الألمانية'), findsNothing);
      expect(find.text('يومياً من 9 صباحاً حتى 6 مساءً'), findsNothing);
      expect(find.text('اتصال'), findsNothing);
      expect(find.text('واتساب'), findsNothing);

      await tester.tap(find.text('تفاصيل الورشة'));
      await settle(tester);
      expect(find.text('ورشة تجريبية'), findsNWidgets(2));
      expect(find.text('صيانة وإصلاح السيارات الألمانية'), findsOneWidget);
      expect(find.textContaining('حمص - الإنشاءات - شارع الحضارة'), findsOneWidget);
      expect(find.text('يومياً من 9 صباحاً حتى 6 مساءً'), findsOneWidget);
      expect(find.text('اتصال'), findsOneWidget);
      expect(find.text('واتساب'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    });

    const String lockMessage = 'يجب إضافة وتأكيد رقم الموبايل لتفعيل رابط الإحالة';

    testWidgets('a marketer without a confirmed phone sees the invitation buttons locked', (WidgetTester tester) async {
      usePhoneScreen(tester);
      final Map<String, dynamic> account = <String, dynamic>{...marketerJson(), 'phone': null, 'has_password': false, 'phone_verified': false};
      final FakeServer server = serverFor(account)
        ..reply('GET', '/api/marketer/dashboard', <String, dynamic>{
          'marketer': <String, dynamic>{
            'name': 'مسوّق الشمال',
            'code': 'MK-1A2B3C',
            'referralUrl': null,
            'phoneVerified': false,
            'referralLocked': true,
          },
          'workshops': 0,
          'commissions': <String, dynamic>{'available': 0, 'held': 0, 'paid': 0, 'total': 0},
        });
      final MemoryStore store = MemoryStore(<String, String>{tokenKey: 'tok-1', userKey: jsonEncode(account)});
      await launchApp(tester, store: store, httpClient: server.client);

      await tester.tap(find.text('لوحتي').last);
      await settle(tester);

      await tester.scrollUntilVisible(find.text(lockMessage), 300, scrollable: find.byType(Scrollable).first);
      expect(find.text(lockMessage), findsOneWidget);
      expect(find.text('كود الدعوة: MK-1A2B3C'), findsNothing);
      expect(tester.widget<SecondaryButton>(find.widgetWithText(SecondaryButton, 'نسخ')).onPressed, isNull);
      expect(tester.widget<PrimaryButton>(find.widgetWithText(PrimaryButton, 'واتساب')).onPressed, isNull);

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('a marketer with a confirmed phone can copy and share the invitation link', (WidgetTester tester) async {
      usePhoneScreen(tester);
      final Map<String, dynamic> account = marketerJson();
      final FakeServer server = serverFor(account);
      final MemoryStore store = MemoryStore(<String, String>{tokenKey: 'tok-1', userKey: jsonEncode(account)});
      await launchApp(tester, store: store, httpClient: server.client);

      await tester.tap(find.text('لوحتي').last);
      await settle(tester);

      await tester.scrollUntilVisible(find.text('كود الدعوة: MK-1A2B3C'), 300, scrollable: find.byType(Scrollable).first);
      expect(find.text(lockMessage), findsNothing);
      expect(tester.widget<SecondaryButton>(find.widgetWithText(SecondaryButton, 'نسخ')).onPressed, isNotNull);
      expect(tester.widget<PrimaryButton>(find.widgetWithText(PrimaryButton, 'واتساب')).onPressed, isNotNull);

      await tester.pumpWidget(const SizedBox.shrink());
    });

    // The page behind (the account tab) keeps its own Scrollable in the tree, so scroll the account data page itself.
    Finder accountDataList() => find.descendant(of: find.byType(AccountDataScreen), matching: find.byType(Scrollable)).first;

    Future<void> openAccountDataPage(WidgetTester tester) async {
      await tester.tap(find.byIcon(Icons.how_to_reg_outlined));
      await settle(tester);
      await tester.scrollUntilVisible(find.text('بيانات الحساب'), 300, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.text('بيانات الحساب'));
      await settle(tester);
    }

    testWidgets('account data of an e-mail account offers to add the phone and a first password', (WidgetTester tester) async {
      usePhoneScreen(tester);
      final Map<String, dynamic> account = <String, dynamic>{...marketerJson(), 'phone': null, 'has_password': false, 'phone_verified': false};
      final FakeServer server = serverFor(account);
      final MemoryStore store = MemoryStore(<String, String>{tokenKey: 'tok-1', userKey: jsonEncode(account)});
      await launchApp(tester, store: store, httpClient: server.client);

      await openAccountDataPage(tester);

      expect(find.text('إضافة رقم الموبايل'), findsWidgets);
      expect(find.text('تغيير رقم الموبايل'), findsNothing);
      await tester.scrollUntilVisible(find.text('إضافة كلمة مرور'), 300, scrollable: accountDataList());
      expect(find.text('إضافة كلمة مرور'), findsOneWidget);
      expect(find.text('كلمة المرور الحالية'), findsNothing, reason: 'there is no current password to ask for');
      expect(find.text('نسيت كلمة المرور؟'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('account data of a normal account keeps "change" and offers "forgot password" without signing out', (WidgetTester tester) async {
      usePhoneScreen(tester);
      final Map<String, dynamic> account = workshopJson();
      final FakeServer server = serverFor(account);
      final MemoryStore store = MemoryStore(<String, String>{tokenKey: 'tok-1', userKey: jsonEncode(account)});
      await launchApp(tester, store: store, httpClient: server.client);

      await openAccountDataPage(tester);

      expect(find.text('تغيير رقم الموبايل'), findsOneWidget);
      expect(find.text('إضافة رقم الموبايل'), findsNothing);
      await tester.scrollUntilVisible(find.text('نسيت كلمة المرور؟'), 300, scrollable: accountDataList());
      // The lazy list may already have built the button just below the screen: bring it fully on screen before tapping.
      await tester.ensureVisible(find.text('نسيت كلمة المرور؟'));
      await tester.pump();
      expect(find.text('كلمة المرور الحالية'), findsWidgets);
      expect(find.text('إضافة كلمة مرور'), findsNothing);

      await tester.tap(find.text('نسيت كلمة المرور؟'));
      await settle(tester);
      expect(find.text('استعادة كلمة المرور'), findsOneWidget);
      expect(find.text('إرسال رمز التحقق'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('Sham Cash checkout requires transaction number, sender name, and receipt without breaking COD', (WidgetTester tester) async {
      usePhoneScreen(tester);
      final Map<String, dynamic> account = workshopJson();
      final FakeServer server = serverFor(account)
        ..reply('GET', '/api/account/addresses', <String, dynamic>{
          'addresses': <Object>[
            <String, dynamic>{'id': 'addr-1', 'label': 'الورشة', 'governorate': 'حمص', 'area': 'الإنشاءات'},
          ],
        })
        ..reply('POST', '/api/orders', <String, dynamic>{'orderId': 'o-cod', 'orderNumber': 99, 'pay': 'cod', 'total': 10.5});
      final MemoryStore store = MemoryStore(<String, String>{
        'euro_intro_seen_v1': '1',
        tokenKey: 'tok-1',
        userKey: jsonEncode(account),
      });
      await launchApp(tester, store: store, httpClient: server.client);

      // Buy directly from home preview card to jump straight to CartScreen.
      final Finder scroll = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(find.text('مختارات متجر اليورو'), 300, scrollable: scroll);
      await tester.scrollUntilVisible(find.text('فلتر زيت'), 300, scrollable: scroll);
      await tester.ensureVisible(find.text('شراء').first);
      await settle(tester);
      await tester.tap(find.text('شراء').first);
      await settle(tester);

      // Switch payment method to Sham Cash.
      final Finder cartScroll = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(find.text('شام كاش'), 300, scrollable: cartScroll);
      await tester.tap(find.text('شام كاش'));
      await settle(tester);

      // Verify both fields appear below the wallet/barcode section and before upload button.
      await tester.scrollUntilVisible(find.text('ارفع إشعار التحويل'), 300, scrollable: cartScroll);
      expect(find.text('رقم العملية'), findsOneWidget);
      expect(find.text('اسم المرسل'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('رقم العملية')).dy,
        lessThan(tester.getTopLeft(find.text('ارفع إشعار التحويل')).dy),
      );
      expect(
        tester.getTopLeft(find.text('اسم المرسل')).dy,
        lessThan(tester.getTopLeft(find.text('ارفع إشعار التحويل')).dy),
      );

      final Finder confirmFinder = find.textContaining('تأكيد الطلب');
      Future<void> tapConfirm() async {
        await tester.scrollUntilVisible(confirmFinder, 300, scrollable: cartScroll);
        await tester.drag(cartScroll, const Offset(0, -180));
        await settle(tester);
        await tester.tap(confirmFinder.first);
        await settle(tester);
      }

      // 1) Missing رقم العملية -> blocked with error.
      await tapConfirm();
      expect(find.text('يرجى إدخال رقم العملية من إشعار شام كاش.'), findsOneWidget);
      expect(server.requestsTo('POST', '/api/orders'), isEmpty);

      // 2) Fill رقم العملية only, missing اسم المرسل -> blocked with error.
      await tester.scrollUntilVisible(find.text('رقم العملية'), -300, scrollable: cartScroll);
      await tester.enterText(find.widgetWithText(TextFormField, 'رقم العملية'), 'SC-887766');
      await tapConfirm();
      expect(find.text('يرجى إدخال اسم المرسل كما يظهر في تطبيق شام كاش.'), findsOneWidget);
      expect(server.requestsTo('POST', '/api/orders'), isEmpty);

      // 3) Fill اسم المرسل too, missing receipt -> blocked with receipt error.
      await tester.scrollUntilVisible(find.text('اسم المرسل'), -300, scrollable: cartScroll);
      await tester.enterText(find.widgetWithText(TextFormField, 'اسم المرسل'), 'سامي العلي');
      await tapConfirm();
      expect(find.text('يرجى إرفاق إشعار تحويل شام كاش لإتمام الطلب.'), findsOneWidget);
      expect(server.requestsTo('POST', '/api/orders'), isEmpty);

      // 4) Switch back to Cash on Delivery -> works cleanly without Sham Cash fields or receipt.
      await tester.ensureVisible(find.text('كاش عند الاستلام'));
      await settle(tester);
      await tester.tap(find.text('كاش عند الاستلام'));
      await settle(tester);
      await tapConfirm();
      if (find.text('متابعة بالدولار').evaluate().isNotEmpty) {
        await tester.tap(find.text('متابعة بالدولار'));
        await settle(tester);
      }
      expect(server.requestsTo('POST', '/api/orders'), hasLength(1));

      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}
