import 'dart:convert';

import 'package:euro_cars/app.dart';
import 'package:euro_cars/screens/auth/auth_widgets.dart';
import 'package:euro_cars/screens/auth/unified_auth_screen.dart';
import 'package:euro_cars/screens/auth/workshop_pending_approval_screen.dart';
import 'package:euro_cars/screens/home/home_screen.dart';
import 'package:euro_cars/screens/splash/animated_splash_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'support/fake_server.dart';
import 'support/fixtures.dart';
import 'support/memory_store.dart';

const MethodChannel _urlLauncherChannel = MethodChannel('plugins.flutter.io/url_launcher');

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

void main() {
  setUpAll(_loadAppFont);

  testWidgets('workshop OTP verification uses pushReplacement to show standalone pending screen and server-backed support button', (WidgetTester tester) async {
    _usePhoneScreen(tester);

    final List<String> launchedUrls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      _urlLauncherChannel,
      (MethodCall call) async {
        if (call.method == 'canLaunch') return true;
        if (call.method == 'launch' || call.method == 'launchUrl') {
          final Object? args = call.arguments;
          if (args is Map && args['url'] != null) {
            launchedUrls.add(args['url'].toString());
          }
          return true;
        }
        return null;
      },
    );
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        _urlLauncherChannel,
        null,
      );
    });

    final FakeServer server = FakeServer()
      ..on('POST', '/api/auth', (http.Request request) {
        final Map<String, dynamic> body = jsonDecode(utf8.decode(request.bodyBytes)) as Map<String, dynamic>;
        if (body['mode'] == 'send-otp') {
          return jsonResponse(<String, dynamic>{'otpRequired': true, 'otpToken': 'otp-tok-ws'});
        }
        if (body['mode'] == 'register') {
          expect(body['role'], 'workshop');
          expect(body['otpCode'], '123456');
          expect(body['otpToken'], 'otp-tok-ws');
          return jsonResponse(<String, dynamic>{
            'ok': true,
            'pendingApproval': true,
            'message': 'تم إرسال طلب تسجيل الورشة للإدارة. سيتم تفعيل الحساب بعد مراجعة البيانات.',
          });
        }
        return jsonResponse(<String, dynamic>{'error': 'unexpected mode'}, 400);
      })
      ..reply('GET', '/api/support/config', <String, dynamic>{
        'whatsappPhone': '+963 911 223 344',
        'message': 'أريد متابعة تفعيل حساب الورشة',
      });

    await tester.pumpWidget(
      EuroApp(
        store: MemoryStore(<String, String>{'euro_intro_seen_v1': '1'}),
        httpClient: server.client,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 2000));
    await tester.pumpAndSettle();

    expect(find.byType(EuroSplashScreen), findsNothing);
    expect(find.byType(UnifiedAuthScreen), findsOneWidget);

    // Choose Workshop / Company role.
    await tester.tap(find.text('شركة / ورشة').first);
    await tester.pumpAndSettle();

    // Fill required workshop fields.
    await tester.enterText(find.byType(TextField).at(0), 'ورشة النور');
    await tester.enterText(find.byType(TextField).at(1), '0951708194');
    await tester.enterText(find.byType(TextField).at(2), 'Password123');

    final Finder continueButton = find.text('متابعة إنشاء الحساب');
    await tester.ensureVisible(continueButton);
    await tester.tap(continueButton);
    await tester.pumpAndSettle();

    // Now on OTP verification step.
    expect(find.text('تأكيد وإنشاء الحساب'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '123456');

    final Finder confirmOtpButton = find.text('تأكيد وإنشاء الحساب');
    await tester.ensureVisible(confirmOtpButton);
    await tester.tap(confirmOtpButton);
    await tester.pumpAndSettle();

    // Should have replaced OTP screen with WorkshopPendingApprovalScreen via pushReplacement.
    expect(find.byType(WorkshopPendingApprovalScreen), findsOneWidget);
    expect(find.byType(UnifiedAuthScreen), findsNothing);
    expect(find.byType(PendingApprovalCard), findsNothing);
    expect(find.text('تأكيد وإنشاء الحساب'), findsNothing);

    final BuildContext pendingContext = tester.element(find.byType(WorkshopPendingApprovalScreen));
    expect(Navigator.of(pendingContext).canPop(), isFalse);

    // Message in center and "تواصل مع الدعم" button directly below it.
    expect(find.text('تم التحقق من رقم الهاتف بنجاح'), findsOneWidget);
    expect(find.text('حساب الورشة بانتظار التفعيل'), findsOneWidget);
    expect(find.textContaining('بانتظار التفعيل والمراجعة من قبل الإدارة'), findsOneWidget);
    final Finder supportButton = find.text('تواصل مع الدعم');
    expect(supportButton, findsOneWidget);
    expect(
      tester.getTopLeft(supportButton).dy,
      greaterThan(tester.getBottomLeft(find.textContaining('بانتظار التفعيل والمراجعة من قبل الإدارة')).dy),
    );

    // Clicking support uses the exact server-configured phone (without hardcoding) via wa.me.
    await tester.tap(supportButton);
    await tester.pumpAndSettle();

    expect(server.requestsTo('GET', '/api/support/config'), isNotEmpty);
    expect(launchedUrls, hasLength(1));
    expect(
      launchedUrls.single,
      'https://wa.me/963911223344?text=${Uri.encodeComponent('أريد متابعة تفعيل حساب الورشة')}',
    );

    // Returning to login keeps the auth Navigator & _Gate intact without going back to OTP.
    await tester.tap(find.text('العودة لتسجيل الدخول'));
    await tester.pumpAndSettle();
    expect(find.byType(UnifiedAuthScreen), findsOneWidget);
    expect(find.text('تسجيل الدخول'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('non-workshop registration after OTP (marketer) signs in directly without showing pending approval screen', (WidgetTester tester) async {
    _usePhoneScreen(tester);
    final Map<String, dynamic> marketer = marketerJson();
    final FakeServer server = FakeServer()
      ..on('POST', '/api/auth', (http.Request request) {
        final Map<String, dynamic> body = jsonDecode(utf8.decode(request.bodyBytes)) as Map<String, dynamic>;
        if (body['mode'] == 'send-otp') {
          return jsonResponse(<String, dynamic>{'otpRequired': true, 'otpToken': 'otp-tok-mk'});
        }
        if (body['mode'] == 'register') {
          expect(body['role'], 'marketer');
          return jsonResponse(<String, dynamic>{'accessToken': 'mk-tok', 'user': marketer});
        }
        return jsonResponse(<String, dynamic>{'error': 'unexpected mode'}, 400);
      })
      ..reply('GET', '/api/parts', <String, dynamic>{'parts': catalogJson()})
      ..reply('GET', '/api/workshops', <String, dynamic>{'workshops': <Object>[]})
      ..reply('GET', '/api/orders', <String, dynamic>{'orders': <Object>[]})
      ..reply('GET', '/api/special-requests', <String, dynamic>{'requests': <Object>[]})
      ..reply('GET', '/api/account/avatar', <String, dynamic>{'error': 'no photo'}, 404)
      ..reply('GET', '/api/notifications', <String, dynamic>{'notifications': <Object>[]});

    await tester.pumpWidget(
      EuroApp(
        store: MemoryStore(<String, String>{
          'euro_intro_seen_v1': '1',
          HomeScreen.welcomeGlassBannerSeenKey: '1',
        }),
        httpClient: server.client,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 2000));
    await tester.pumpAndSettle();

    await tester.tap(find.text('مسوّق').first);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(0), 'مسوّق جديد');
    await tester.enterText(find.byType(TextField).at(1), '0951708195');
    await tester.enterText(find.byType(TextField).at(2), 'Password123');

    await tester.ensureVisible(find.text('متابعة إنشاء الحساب'));
    await tester.tap(find.text('متابعة إنشاء الحساب'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '654321');
    await tester.ensureVisible(find.text('تأكيد وإنشاء الحساب'));
    await tester.tap(find.text('تأكيد وإنشاء الحساب'));
    await tester.pumpAndSettle();

    expect(find.byType(WorkshopPendingApprovalScreen), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
