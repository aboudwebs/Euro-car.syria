// Application state: session, catalog, cart, orders, dashboards and profile.
//
// One ChangeNotifier keeps the screens simple. Every network call goes through ApiClient, every local value
// through SessionStore, so the whole class can be tested with a mock HTTP client and an in-memory store.

import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../core/api_client.dart';
import '../core/cart.dart';
import '../core/config.dart';
import '../core/display.dart';
import '../core/images.dart';
import '../core/json_utils.dart';
import '../core/models.dart';
import '../core/push_notifications.dart';
import '../core/platform_info.dart' as platform_info;
import '../core/referral.dart';
import '../core/session_store.dart';
import '../core/text_utils.dart';
import '../screens/workshops/workshops_screen.dart' show WorkshopDirectoryItem, computeTopWorkshopIds;

enum SessionStatus { restoring, signedOut, signedIn, guest }

/// Positions of the main tabs in the bottom navigation bar.
const int tabCatalog = 0;
const int tabCart = 1;
const int tabOrders = 2;
const int tabDashboard = 3;
const int tabAccount = 4;
const int tabWorkshops = 5;

/// What the orders tab lists: the catalog orders or the special requests.
enum OrdersView { orders, requests }

class AppState extends ChangeNotifier {
  AppState({required this.api, required this.store}) {
    api.onUnauthorized = _handleUnauthorized;
    PushNotifications.setTapHandler(_handlePushTap);
    PushNotifications.setTokenRefreshHandler(_registerRefreshedPushToken);
  }

  final ApiClient api;
  final SessionStore store;

  bool _disposed = false;

  /// Bumped whenever a session starts or ends, so answers to old requests are ignored.
  int _epoch = 0;

  /// Calls in flight that make the server replace the session token (a password change), and whether a 401 was
  /// held back meanwhile (see [_rotatingSession]).
  int _tokenRotations = 0;
  bool _unauthorizedHeld = false;

  SessionStatus _status = SessionStatus.restoring;
  AppUser? _user;
  String? _sessionNotice;
  ThemeMode _themeMode = ThemeMode.light;

  List<Part> _parts = const <Part>[];
  Future<void>? _partsLoadFuture;
  Future<void>? _workshopsLoadFuture;
  bool _partsLoading = false;
  bool _partsLoaded = false;
  String? _partsError;

  List<WorkshopDirectoryItem> _workshops = const <WorkshopDirectoryItem>[];
  bool _workshopsLoading = false;
  bool _workshopsLoaded = false;
  String? _workshopsError;

  final Map<String, int> _cart = <String, int>{};
  String? _cartNotice;
  Future<void> _cartWrites = Future<void>.value();

  List<Order> _orders = const <Order>[];
  List<UserNotification> _notifications = const <UserNotification>[];
  bool _notificationsLoading = false;
  String? _notificationsError;
  Timer? _notificationsTimer;
  Future<void>? _ordersLoadFuture;
  bool _ordersLoading = false;
  bool _ordersLoaded = false;
  String? _ordersError;

  List<SpecialRequest> _requests = const <SpecialRequest>[];
  bool _requestsLoading = false;
  bool _requestsLoaded = false;
  String? _requestsError;

  WorkshopDashboard? _workshopDashboard;
  MarketerDashboard? _marketerDashboard;
  bool _dashboardLoading = false;
  String? _dashboardError;

  Uint8List? _avatarBytes;
  DateTime? _lastResumeRefresh;
  Map<String, String>? _pendingPushTap;
  ReferralInput? _pendingReferral;

  // Display preferences (device-wide, kept across sign-outs) and what makes the whole UI rebuild when they change.
  String _language = languageArabic;
  String _currency = currencyUsd;
  int _displayVersion = 0;
  bool _canUseSypInvoices = false;
  double? _invoiceRate;
  bool? _introSeen;

  List<SavedAddress> _addresses = const <SavedAddress>[];
  bool _addressesLoaded = false;
  bool _addressesLoading = false;
  String? _addressesError;
  bool _addressesReady = true;
  String? _checkoutAddressId;

  List<SavedVehicle> _vehicles = const <SavedVehicle>[];
  bool _vehiclesLoaded = false;
  bool _vehiclesLoading = false;
  String? _vehiclesError;
  bool _vehiclesReady = true;

  DeletionRequest? _deletion;
  String? _deletionOtpToken;
  bool _deletionLoaded = false;

  /// A catalog search requested from another screen (a scanned or saved VIN); the catalog tab picks it up once.
  String? _pendingCatalogQuery;

  int _tab = tabCatalog;
  OrdersView _ordersView = OrdersView.orders;

  // ---------------------------------------------------------------- read-only view for the screens

  SessionStatus get status => _status;
  AppUser? get user => _user;
  bool get isSignedIn => _status == SessionStatus.signedIn && _user != null;
  bool get isGuest => _status == SessionStatus.guest;
  String? get sessionNotice => _sessionNotice;
  bool? get introSeen => _introSeen;

  Future<void> markIntroSeen() async {
    _introSeen = true;
    await _safeWrite('euro_intro_seen_v1', '1');
  }

  void setPendingReferral(ReferralInput referral) {
    if (referral.isEmpty) return;
    _pendingReferral = referral;
    notifyListeners();
  }

  ReferralInput? takePendingReferral() {
    final ReferralInput? referral = _pendingReferral;
    _pendingReferral = null;
    return referral;
  }
  ThemeMode get themeMode => _themeMode;

  List<Part> get parts => _parts;
  bool get partsLoading => _partsLoading;
  bool get partsLoaded => _partsLoaded;
  String? get partsError => _partsError;

  List<WorkshopDirectoryItem> get workshops => _workshops;
  bool get workshopsLoading => _workshopsLoading;
  bool get workshopsLoaded => _workshopsLoaded;
  String? get workshopsError => _workshopsError;

  /// Workshops sorted descending by total pulled parts, then completed orders.
  List<WorkshopDirectoryItem> get topWorkshops {
    final List<WorkshopDirectoryItem> sorted = List<WorkshopDirectoryItem>.from(_workshops);
    sorted.sort((WorkshopDirectoryItem a, WorkshopDirectoryItem b) {
      final int byParts = b.pulledPartsCount.compareTo(a.pulledPartsCount);
      if (byParts != 0) return byParts;
      return b.completedOrdersCount.compareTo(a.completedOrdersCount);
    });
    return sorted;
  }

  /// IDs of the top 5 workshops eligible for the gold/yellow pulling badge.
  Set<String> get topWorkshopIds {
    final Set<String> ids = computeTopWorkshopIds(_workshops);
    for (final WorkshopDirectoryItem workshop in _workshops) {
      if (workshop.isTopWorkshop && workshop.id.isNotEmpty) {
        ids.add(workshop.id);
      }
    }
    return ids;
  }

  bool isWorkshopTopFive(WorkshopDirectoryItem workshop) {
    return workshop.isTopWorkshop || topWorkshopIds.contains(workshop.id);
  }

  Map<String, int> get cartItems => Map<String, int>.unmodifiable(_cart);
  String? get cartNotice => _cartNotice;
  int qtyInCart(String partId) => _cart[partId] ?? 0;

  /// Cart entries joined with the catalog (entries whose part is not in the catalog are left out).
  List<CartLine> get cartLines {
    final List<CartLine> lines = <CartLine>[];
    for (final Part part in _parts) {
      final int qty = _cart[part.id] ?? 0;
      if (qty > 0) {
        lines.add(CartLine(part, qty));
      }
    }
    return lines;
  }

  double get cartTotalAmount => cartTotal(cartLines);

  /// Units in the cart, as shown on the badge.
  int get cartItemCount {
    if (!_partsLoaded) {
      return cartCount(_cart);
    }
    int count = 0;
    for (final CartLine line in cartLines) {
      count += line.qty;
    }
    return count;
  }

  List<Order> get orders => _orders;
  List<UserNotification> get notifications => _notifications;
  int get unreadNotificationCount => _notifications.where((n) => !n.isRead).length;
  bool get notificationsLoading => _notificationsLoading;
  String? get notificationsError => _notificationsError;
  bool get ordersLoading => _ordersLoading;
  bool get ordersLoaded => _ordersLoaded;
  String? get ordersError => _ordersError;

  List<SpecialRequest> get requests => _requests;
  bool get requestsLoading => _requestsLoading;
  bool get requestsLoaded => _requestsLoaded;
  String? get requestsError => _requestsError;

  WorkshopDashboard? get workshopDashboard => _workshopDashboard;
  MarketerDashboard? get marketerDashboard => _marketerDashboard;
  bool get dashboardLoading => _dashboardLoading;
  bool get dashboardLoaded => _user?.isIndependentCustomer == true || _workshopDashboard != null || _marketerDashboard != null;
  String? get dashboardError => _dashboardError;

  Uint8List? get avatarBytes => _avatarBytes;

  int get selectedTab => _tab;
  OrdersView get ordersView => _ordersView;

  String get language => _language;
  String get currency => _currency;

  /// Changes whenever the language or the displayed currency changes; the app rebuilds its tree on it.
  int get displayVersion => _displayVersion;

  /// True once the admin has published a USD to SYP rate, so prices can be shown in Syrian pounds.
  bool get canShowSyp => (DisplayPrefs.sypRate ?? 0) > 0;
  bool get canUseSypInvoices => _canUseSypInvoices && (_invoiceRate ?? 0) > 0;
  double? get invoiceRate => canUseSypInvoices ? _invoiceRate : null;

  List<SavedAddress> get addresses => _addresses;
  bool get addressesLoaded => _addressesLoaded;
  bool get addressesLoading => _addressesLoading;
  String? get addressesError => _addressesError;

  /// False when the server answered that the saved-address feature is not installed yet (SQL update pending).
  bool get addressesReady => _addressesReady;

  /// The address that will be attached to the next order: the one picked in the cart, else the default one.
  SavedAddress? get checkoutAddress {
    if (_addresses.isEmpty) {
      return null;
    }
    final String? picked = _checkoutAddressId;
    for (final SavedAddress address in _addresses) {
      if (address.id == picked) {
        return address;
      }
    }
    for (final SavedAddress address in _addresses) {
      if (address.isDefault) {
        return address;
      }
    }
    return _addresses.first;
  }

  List<SavedVehicle> get vehicles => _vehicles;
  bool get vehiclesLoaded => _vehiclesLoaded;
  bool get vehiclesLoading => _vehiclesLoading;
  String? get vehiclesError => _vehiclesError;
  bool get vehiclesReady => _vehiclesReady;

  /// The pending account deletion, or null when none (or not loaded yet).
  DeletionRequest? get deletion => _deletion;
  bool get deletionLoaded => _deletionLoaded;

  List<Order> get activeOrders => _orders.where((Order o) => o.isActive).toList();
  List<Order> get previousOrders => _orders.where((Order o) => !o.isActive).toList();

  String? get pendingCatalogQuery => _pendingCatalogQuery;

  // ---------------------------------------------------------------- navigation

  /// Switches the main tab and quietly refreshes the data that tab shows.
  void selectTab(int index) {
    final AppUser? current = _user;
    if ((current == null && !isGuest) || index < tabCatalog || index > tabWorkshops) {
      return;
    }
    if (index != _tab) {
      _tab = index;
      notifyListeners();
    }
    if (index == tabCart) {
      unawaited(loadSettings());
      // Stock may have changed, and a workshop needs its current debt balance to offer the debt ledger.
      unawaited(loadParts(silent: true));
      if (current?.isWorkshop == true) {
        unawaited(loadDashboard(silent: true));
      }
    } else if (index == tabOrders) {
      unawaited(loadOrders(silent: true));
      unawaited(loadRequests(silent: true));
    } else if (index == tabDashboard) {
      unawaited(loadDashboard(silent: true));
    } else if (index == tabAccount) {
      unawaited(loadNotifications(silent: true));
    }
  }

  void setOrdersView(OrdersView view) {
    if (view != _ordersView) {
      _ordersView = view;
      notifyListeners();
    }
  }

  /// Opens the orders tab on the list of special requests.
  void showSpecialRequests() {
    setOrdersView(OrdersView.requests);
    selectTab(tabOrders);
  }

  // ---------------------------------------------------------------- lifecycle

  @override
  void notifyListeners() {
    if (!_disposed) {
      super.notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _notificationsTimer?.cancel();
    _notificationsTimer = null;
    PushNotifications.setTapHandler(null);
    PushNotifications.setTokenRefreshHandler(null);
    api.onUnauthorized = null;
    super.dispose();
  }

  /// Reads the saved theme and session. Never throws: a keystore error (for example after a device restore)
  /// simply leads to the sign-in screen instead of an endless spinner.
  Future<void> restore() async {
    _themeMode = _themeFromName(await _safeRead(themeKey));
    _language = (await _safeRead(languageKey)) == languageEnglish ? languageEnglish : languageArabic;
    _currency = (await _safeRead(currencyKey)) == currencySyp ? currencySyp : currencyUsd;
    _introSeen = (await _safeRead('euro_intro_seen_v1')) == '1';
    _applyDisplayPrefs();

    if (kIsWeb) {
      // The browser owns the HttpOnly euro_session cookie; never read or persist a bearer token in web storage.
      try {
        final Map<String, dynamic> profile = await api.getProfile();
        final Object? userValue = profile['user'];
        final AppUser? restored = userValue is Map ? _parseStoredUser(jsonEncode(userValue)) : null;
        if (restored != null) {
          _beginSession('', restored);
          await _restoreCart();
          notifyListeners();
          _loadAfterSignIn();
          return;
        }
      } catch (_) {
        // A network failure must not leave the startup gate spinning forever.
      }
      _status = SessionStatus.signedOut;
      notifyListeners();
      return;
    }

    final String? savedToken = await _safeRead(tokenKey);
    final String? savedUser = await _safeRead(userKey);
    final AppUser? restored = (savedToken != null && savedToken.isNotEmpty && savedUser != null)
        ? _parseStoredUser(savedUser)
        : null;

    if (savedToken == null || restored == null) {
      if (savedToken != null || savedUser != null) {
        // Unreadable or incomplete session: clean it up instead of failing later.
        await _safeDelete(tokenKey);
        await _safeDelete(userKey);
      }
      _status = SessionStatus.signedOut;
      notifyListeners();
      return;
    }

    _beginSession(savedToken, restored);
    await _restoreCart();
    notifyListeners();
    _loadAfterSignIn();
  }

  AppUser? _parseStoredUser(String text) {
    try {
      final Object? decoded = jsonDecode(text);
      if (decoded is! Map<String, dynamic>) {
        return null;
      }
      final AppUser parsed = AppUser.fromJson(decoded);
      return parsed.id.isNotEmpty && parsed.isCustomer ? parsed : null;
    } on FormatException {
      return null;
    }
  }

  void _beginSession(String token, AppUser account) {
    _epoch++;
    api.token = kIsWeb ? null : token;
    _user = account;
    _status = SessionStatus.signedIn;
    _sessionNotice = null;
    _resetData();
  }

  void _resetData() {
    _canUseSypInvoices = false;
    _invoiceRate = null;
    _parts = const <Part>[];
    _partsLoading = false;
    _partsLoaded = false;
    _partsError = null;
    _workshops = const <WorkshopDirectoryItem>[];
    _workshopsLoading = false;
    _workshopsLoaded = false;
    _workshopsError = null;
    _cart.clear();
    _cartNotice = null;
    _orders = const <Order>[];
    _notifications = const <UserNotification>[];
    _notificationsLoading = false;
    _notificationsError = null;
    _ordersLoading = false;
    _ordersLoaded = false;
    _ordersError = null;
    _requests = const <SpecialRequest>[];
    _requestsLoading = false;
    _requestsLoaded = false;
    _requestsError = null;
    _workshopDashboard = null;
    _marketerDashboard = null;
    _dashboardLoading = false;
    _dashboardError = null;
    _avatarBytes = null;
    _lastResumeRefresh = null;
    _tab = tabCatalog;
    _ordersView = OrdersView.orders;
    _addresses = const <SavedAddress>[];
    _addressesLoaded = false;
    _addressesLoading = false;
    _addressesError = null;
    _addressesReady = true;
    _checkoutAddressId = null;
    _vehicles = const <SavedVehicle>[];
    _vehiclesLoaded = false;
    _vehiclesLoading = false;
    _vehiclesError = null;
    _vehiclesReady = true;
    _deletion = null;
    _deletionOtpToken = null;
    _deletionLoaded = false;
    _pendingCatalogQuery = null;
  }

  void _loadAfterSignIn() {
    final pendingTap = _pendingPushTap;
    if (pendingTap != null) {
      _pendingPushTap = null;
      _handlePushTap(pendingTap);
    }
    unawaited(_registerPushToken());
    _notificationsTimer?.cancel();
    _notificationsTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (_user != null) unawaited(loadNotifications(silent: true));
    });
    unawaited(loadParts());
    unawaited(loadWorkshops(silent: true));
    unawaited(loadAvatar());
    unawaited(refreshProfile());
    unawaited(loadSettings());
    unawaited(loadAddresses(silent: true));
    unawaited(loadVehicles(silent: true));
    unawaited(loadDeletion(silent: true));
    unawaited(loadNotifications(silent: true));
    if (_user?.isIndependentCustomer == true) unawaited(loadOrders(silent: true));
  }

  Future<void> _registerPushToken() async {
    if (kIsWeb) return;
    final int epoch = _epoch;
    final String? pushToken = await PushNotifications.requestPermissionAndGetToken();
    if (pushToken == null || pushToken.isEmpty || epoch != _epoch || !isSignedIn) return;
    await _registerRefreshedPushToken(pushToken);
  }

  Future<void> _registerRefreshedPushToken(String pushToken) async {
    if (kIsWeb || pushToken.isEmpty || !isSignedIn) return;
    try {
      await api.postJson('/api/push/register', <String, dynamic>{
        'token': pushToken,
        'platform': platform_info.isIOS ? 'ios' : 'android',
      });
    } catch (_) {
      // Push registration is best-effort; it must never block sign-in or app startup.
    }
  }

  Future<void> _unregisterPushToken(String pushToken) async {
    if (kIsWeb) return;
    try {
      await api.deleteJson('/api/push/register?token=${Uri.encodeQueryComponent(pushToken)}');
    } catch (_) {
      // Sign-out must complete even if the server is offline.
    }
  }

  void _handlePushTap(Map<String, String> data) {
    if (!isSignedIn) {
      _pendingPushTap = data;
      return;
    }
    final String screen = data['screen'] ?? '';
    if (screen == 'orders' || screen == 'requests') {
      if (screen == 'requests') _ordersView = OrdersView.requests;
      selectTab(tabOrders);
    } else if (screen == 'dashboard') {
      selectTab(tabDashboard);
    } else if (screen == 'account') {
      selectTab(tabAccount);
    } else {
      selectTab(tabAccount);
    }
  }

  // ---------------------------------------------------------------- sign in / register / sign out

  Future<AuthResult> login({
    String? role,
    required String phone,
    required String password,
  }) async {
    try {
      final Map<String, dynamic> data = await api.postJson(
        '/api/auth',
        <String, dynamic>{
          'mode': 'login',
          'client': kIsWeb ? 'web' : 'mobile',
          if (role != null && role.isNotEmpty) 'role': role,
          'phone': phone.trim(),
          'password': password,
        },
        auth: false,
      );
      return await _completeSignIn(data);
    } on ApiException catch (error) {
      if (error.pendingApproval) {
        return AuthResult(AuthResultKind.pendingApproval, error.message);
      }
      return AuthResult(AuthResultKind.failed, error.message);
    } catch (_) {
      return const AuthResult(AuthResultKind.failed, unexpectedMessage);
    }
  }

  /// Exchanges a phone-verified Firebase identity for an existing EURO account session.
  /// A new identity is returned to the registration form without creating a partial EURO user.
  Future<AuthResult> exchangeFirebaseIdentity({
    required String idToken,
    String phone = '',
    String otpCode = '',
    String otpToken = '',
  }) async {
    try {
      final Map<String, dynamic> data = await api.postJson(
        '/api/auth/firebase',
        <String, dynamic>{
          'idToken': idToken,
          'client': kIsWeb ? 'web' : 'mobile',
          if (phone.trim().isNotEmpty) 'phone': canonicalPhone(phone),
          if (otpCode.trim().isNotEmpty) 'otpCode': toWesternDigits(otpCode).trim(),
          if (otpToken.trim().isNotEmpty) 'otpToken': otpToken,
        },
        auth: false,
      );
      if (data['registrationRequired'] == true) {
        return const AuthResult(AuthResultKind.registrationRequired);
      }
      if (data['pendingApproval'] == true) {
        return AuthResult(
          AuthResultKind.pendingApproval,
          asString(data['error'], 'حسابك قيد المراجعة من قِبل الإدارة.'),
        );
      }
      return await _completeSignIn(data);
    } on ApiException catch (error) {
      if (error.pendingApproval) return AuthResult(AuthResultKind.pendingApproval, error.message);
      return AuthResult(AuthResultKind.failed, error.message);
    } catch (_) {
      return const AuthResult(AuthResultKind.failed, unexpectedMessage);
    }
  }

  /// Creates a EURO workshop, marketer or independent customer account after Firebase identity and phone OTP verification.
  Future<AuthResult> registerFirebase({
    required String idToken,
    required String role,
    String name = '',
    String phone = '',
    String password = '',
    String otpCode = '',
    String otpToken = '',
    String license = '',
    bool manualVerification = false,
    String city = '',
    String specs = '',
    String refCode = '',
    String refSignature = '',
  }) async {
    try {
      final Map<String, dynamic> data = await api.postJson(
        '/api/auth/firebase/register',
        <String, dynamic>{
          'idToken': idToken,
          'client': kIsWeb ? 'web' : 'mobile',
          'role': role,
          if (name.trim().isNotEmpty) 'name': name.trim(),
          if (phone.trim().isNotEmpty) 'phone': canonicalPhone(phone),
          if (password.isNotEmpty) 'password': password,
          if (otpCode.trim().isNotEmpty) 'otpCode': toWesternDigits(otpCode).trim(),
          if (otpToken.trim().isNotEmpty) 'otpToken': otpToken,
          if (role == 'workshop' && license.trim().isNotEmpty) 'license': license.trim(),
          if (role == 'workshop' && manualVerification) 'manualVerification': true,
          if (role == 'workshop') 'city': city.trim(),
          if (role == 'workshop') 'spec': specs.trim(),
          if (role == 'workshop' && refCode.trim().isNotEmpty) 'refCode': refCode.trim(),
          if (role == 'workshop' && refSignature.trim().isNotEmpty) 'refSignature': refSignature.trim(),
        },
        auth: false,
      );
      if (data['pendingApproval'] == true) {
        return AuthResult(
          AuthResultKind.pendingApproval,
          asString(data['message'], 'تم إرسال طلب تسجيل الورشة للإدارة للمراجعة.'),
        );
      }
      final AuthResult result = await _completeSignIn(data);
      return result;
    } on ApiException catch (error) {
      return AuthResult(AuthResultKind.failed, error.message);
    } catch (error) {
      return const AuthResult(AuthResultKind.failed, unexpectedMessage);
    }
  }

  /// Completes an OAuth account's profile after the SMS code has been verified by the server.
  Future<void> completeFirebaseProfile({
    required String idToken,
    required String name,
    required String phone,
    required String otpCode,
    required String otpToken,
  }) async {
    final Map<String, dynamic> data = await api.postJson(
      '/api/auth/firebase/complete-profile',
      <String, dynamic>{
        'idToken': idToken,
          'client': kIsWeb ? 'web' : 'mobile',
        'name': name.trim(),
        'phone': canonicalPhone(phone),
        'otpCode': toWesternDigits(otpCode).trim(),
        'otpToken': otpToken,
      },
      auth: false,
    );
    final AuthResult result = await _completeSignIn(data);
    if (!result.isSignedIn) {
      throw ApiException(result.message.isEmpty ? 'تعذر إكمال توثيق الحساب.' : result.message);
    }
  }

  /// Opens the public, read-only catalog without creating a user session.
  void startGuestSession() {
    if (_status == SessionStatus.guest) return;
    _epoch++;
    api.token = null;
    _user = null;
    _sessionNotice = null;
    _status = SessionStatus.guest;
    _resetData();
    notifyListeners();
    unawaited(loadParts());
    unawaited(loadWorkshops(silent: true));
  }

  /// Leaves guest browsing and returns to the welcome / sign-in screen.
  void exitGuestSession() {
    if (_status != SessionStatus.guest) return;
    _epoch++;
    api.token = null;
    _user = null;
    _status = SessionStatus.signedOut;
    _resetData();
    notifyListeners();
  }

  /// Requests an SMS verification code before account creation.
  Future<String> requestRegistrationOtp({required String phone, String role = "workshop"}) async {
    final Map<String, dynamic> data = await api.postJson(
      '/api/auth',
      <String, dynamic>{
        'mode': 'send-otp',
        'client': kIsWeb ? 'web' : 'mobile',
        'role': role,
        'phone': canonicalPhone(phone),
      },
      auth: false,
    );
    if (data['otpRequired'] == false) return '';
    final Object? token = data['otpToken'];
    if (token is! String || token.isEmpty) {
      throw const ApiException('لم يرجع الخادم رمز تحقق صالحاً. حاول مجدداً.');
    }
    return token;
  }

  /// Creates an account. A workshop must be approved by an admin first (pending result); a marketer is signed in
  /// immediately. [refCode] / [refSignature] come from a marketer's signed invitation link.
  Future<AuthResult> register({
    required String role,
    required String name,
    required String phone,
    required String password,
    String license = '',
    bool manualVerification = false,
    String city = '',
    String specs = '',
    String refCode = '',
    String refSignature = '',
    String otpCode = '',
    String otpToken = '',
  }) async {
    final String? registrationPushToken = kIsWeb ? null : await PushNotifications.requestPermissionAndGetToken();
    final Map<String, dynamic> body = <String, dynamic>{
      'mode': 'register',
      'client': kIsWeb ? 'web' : 'mobile',
      'role': role,
      'name': name.trim(),
      'phone': canonicalPhone(phone),
      'password': password,
      if (otpCode.trim().isNotEmpty && otpToken.trim().isNotEmpty) 'otpCode': toWesternDigits(otpCode).trim(),
      if (otpCode.trim().isNotEmpty && otpToken.trim().isNotEmpty) 'otpToken': otpToken,
      if (registrationPushToken != null && registrationPushToken.isNotEmpty) 'pushToken': registrationPushToken,
    };
    if (role == 'workshop') {
      body['license'] = license.trim();
      if (manualVerification) body['manualVerification'] = true;
      body['city'] = city.trim();
      body['spec'] = specs;
      if (refCode.trim().isNotEmpty) {
        body['refCode'] = refCode.trim();
      }
      if (refSignature.trim().isNotEmpty) {
        body['refSignature'] = refSignature.trim();
      }
    }
    try {
      final Map<String, dynamic> data = await api.postJson('/api/auth', body, auth: false);
      if (data['pendingApproval'] == true) {
        return AuthResult(
          AuthResultKind.pendingApproval,
          asString(
            data['message'],
            'تم إرسال طلب تسجيل الورشة للإدارة. سيتم تفعيل الحساب بعد مراجعة البيانات.',
          ),
        );
      }
      return await _completeSignIn(data);
    } on ApiException catch (error) {
      if (error.pendingApproval) {
        return AuthResult(AuthResultKind.pendingApproval, error.message);
      }
      return AuthResult(AuthResultKind.failed, error.message);
    } catch (_) {
      return const AuthResult(AuthResultKind.failed, unexpectedMessage);
    }
  }

  Future<AuthResult> _completeSignIn(Map<String, dynamic> data) async {
    final Object? tokenValue = data['accessToken'];
    final Object? userValue = data['user'];
    if (userValue is! Map || (!kIsWeb && (tokenValue is! String || tokenValue.isEmpty))) {
      return const AuthResult(AuthResultKind.failed, 'الخادم لم يرجع جلسة تطبيق صالحة');
    }
    final AppUser account = AppUser.fromJson(asMap(userValue));
    if (account.id.isEmpty || !account.isCustomer) {
      return const AuthResult(AuthResultKind.failed, 'هذا النوع من الحسابات غير متاح في التطبيق.');
    }
    final String sessionToken = kIsWeb ? '' : tokenValue as String;
    if (kIsWeb) {
      await _safeDelete(tokenKey);
      await _safeDelete(userKey);
    } else {
      await _safeWrite(tokenKey, sessionToken);
      await _safeWrite(userKey, jsonEncode(account.toJson()));
    }
    _beginSession(sessionToken, account);
    await _restoreCart();
    notifyListeners();
    _loadAfterSignIn();
    return const AuthResult(AuthResultKind.signedIn);
  }

  /// Signs out on purpose: the saved cart is cleared too, and the server is told (best effort, never blocking).
  Future<void> logout() => _endSession(clearCart: true, serverLogout: true);

  /// Signs this account out on every device (POST /api/auth/logout-all revokes all its tokens), then ends the
  /// session here too. Throws [ApiException] when the server cannot be reached or refuses: the user then stays
  /// signed in and can try again, so a security action never looks successful when it was not.
  Future<void> logoutAllDevices() async {
    if (_user == null) {
      return;
    }
    // Unregister this device's push token first: once all tokens are revoked the call would be refused.
    final String? pushToken = kIsWeb ? null : await PushNotifications.currentToken();
    if (pushToken != null && pushToken.isNotEmpty) {
      await _unregisterPushToken(pushToken);
    }
    await _guard(() => api.postJson('/api/auth/logout-all', <String, dynamic>{}));
    await _endSession(clearCart: true);
  }

  bool _checkingUnauthorized = false;

  void _handleUnauthorized() {
    if (_status != SessionStatus.signedIn) return;
    if (_tokenRotations > 0) {
      // A password change is in flight: this 401 may only mean the old token was just replaced.
      _unauthorizedHeld = true;
      return;
    }
    if (_checkingUnauthorized) return;
    _checkingUnauthorized = true;
    unawaited(_confirmSessionAfterUnauthorized(_epoch, api.token));
  }

  /// Confirm the shared session before clearing it: one route-specific 401 must not sign out the whole app.
  Future<void> _confirmSessionAfterUnauthorized(int epoch, String? token) async {
    try {
      final Map<String, dynamic> profile = await api.getProfile();
      if (epoch != _epoch || token != api.token || _status != SessionStatus.signedIn) return;
      if (profile['user'] == null) {
        await _endSession(
          clearCart: false,
          notice: 'انتهت جلسة الدخول. سجّل الدخول مجدداً للمتابعة.',
        );
      } else if (profile['user'] is Map) {
        _mergeUser(asMap(profile['user']));
        notifyListeners();
      }
    } catch (_) {
      // Network and server errors do not erase a locally saved session.
    } finally {
      _checkingUnauthorized = false;
    }
  }

  Future<void> _endSession({required bool clearCart, String? notice, bool serverLogout = false}) async {
    if (serverLogout && (kIsWeb || api.token != null)) {
      // Best effort and not awaited: the request is built now, with the token that is about to be cleared.
      unawaited(api.logoutBestEffort());
    }
    final String? pushToken = await PushNotifications.currentToken();
    if (pushToken != null && pushToken.isNotEmpty && api.token != null) {
      unawaited(_unregisterPushToken(pushToken));
    }
    _notificationsTimer?.cancel();
    _notificationsTimer = null;
    _epoch++;
    api.token = null;
    _user = null;
    _status = SessionStatus.signedOut;
    _sessionNotice = notice;
    _resetData();
    notifyListeners();
    await _safeDelete(tokenKey);
    await _safeDelete(userKey);
    if (clearCart) {
      await _safeDelete(cartKey);
    }
  }

  void dismissSessionNotice() {
    if (_sessionNotice != null) {
      _sessionNotice = null;
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------- theme

  void setThemeMode(ThemeMode mode) {
    if (mode == _themeMode) {
      return;
    }
    _themeMode = mode;
    notifyListeners();
    unawaited(_safeWrite(themeKey, _themeName(mode)));
  }

  static String _themeName(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return 'light';
      case ThemeMode.system:
        return 'system';
      case ThemeMode.dark:
        return 'dark';
    }
  }

  static ThemeMode _themeFromName(String? name) {
    switch (name) {
      case 'light':
        return ThemeMode.light;
      case 'system':
        return ThemeMode.system;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.light;
    }
  }

  // ---------------------------------------------------------------- language and currency

  void _applyDisplayPrefs() {
    DisplayPrefs.language = _language;
    DisplayPrefs.currency = _currency;
  }

  /// Switches the interface between Arabic and English. The app rebuilds as a whole (see [displayVersion]).
  void setLanguage(String code) {
    final String next = code == languageEnglish ? languageEnglish : languageArabic;
    if (next == _language) {
      return;
    }
    _language = next;
    _applyDisplayPrefs();
    _displayVersion++;
    notifyListeners();
    unawaited(_safeWrite(languageKey, next));
  }

  /// Chooses the currency prices are shown in. Returns false when Syrian pounds were asked for but the admin has
  /// not published an exchange rate yet (the choice is then left unchanged).
  bool setCurrency(String code) {
    final String next = code == currencySyp ? currencySyp : currencyUsd;
    if (next == currencySyp && !canShowSyp) {
      return false;
    }
    if (next != _currency) {
      _currency = next;
      _applyDisplayPrefs();
      _displayVersion++;
      notifyListeners();
      unawaited(_safeWrite(currencyKey, next));
    }
    return true;
  }

  /// Reads the exchange rate the admin published (GET /api/settings). Quiet: without a rate prices stay in dollars.
  Future<void> loadSettings() async {
    if (_user == null) {
      return;
    }
    final int epoch = _epoch;
    try {
      final Map<String, dynamic> data = await api.getJson('/api/settings');
      if (epoch != _epoch) {
        return;
      }
      final double? rate = asDouble(data['usdToSyp']);
      final double? next = (rate != null && rate > 0) ? rate : null;
      final bool wasShowing = DisplayPrefs.showSyp;
      final double? previous = DisplayPrefs.sypRate;
      final bool previousInvoiceReady = _canUseSypInvoices;
      final double? previousInvoiceRate = _invoiceRate;
      _canUseSypInvoices = data['canUseSypInvoices'] == true && next != null;
      _invoiceRate = next;
      DisplayPrefs.sypRate = next;
      if (DisplayPrefs.showSyp != wasShowing || (DisplayPrefs.showSyp && previous != next) ||
          previousInvoiceReady != _canUseSypInvoices || previousInvoiceRate != _invoiceRate) {
        _displayVersion++;
      }
      notifyListeners();
    } catch (_) {
      // Invoice currency must fail closed when the current stability check cannot be reached.
      _canUseSypInvoices = false;
      _invoiceRate = null;
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------- loading helpers

  /// Runs one read request and reports its progress. Quiet refreshes ([silent]) of data already on screen
  /// do not flash a spinner or an error banner.
  Future<void> _runLoad<T>({
    required bool silent,
    required bool hasData,
    required Future<T> Function() fetch,
    required void Function(T value) apply,
    required void Function(bool loading, String? error) report,
    bool allowGuest = false,
  }) async {
    if (_user == null && !(allowGuest && isGuest)) {
      return;
    }
    final int epoch = _epoch;
    final bool visible = !silent || !hasData;
    if (visible) {
      report(true, null);
      notifyListeners();
    }
    try {
      final T value = await fetch();
      if (epoch != _epoch) {
        return;
      }
      apply(value);
      report(false, null);
    } on ApiException catch (error) {
      if (epoch != _epoch) {
        return;
      }
      report(false, visible ? error.message : null);
    } catch (_) {
      if (epoch != _epoch) {
        return;
      }
      report(false, visible ? unexpectedMessage : null);
    }
    notifyListeners();
  }

  /// Converts anything unexpected into a message that can be shown to the user.
  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on ApiException {
      rethrow;
    } on Exception {
      throw const ApiException(unexpectedMessage);
    }
  }

  // ---------------------------------------------------------------- catalog

  Future<void> loadParts({bool silent = false}) {
    final Future<void>? inFlight = _partsLoadFuture;
    if (inFlight != null) return inFlight;
    late final Future<void> request;
    request = _runLoad<List<Part>>(
      silent: silent,
      allowGuest: true,
      hasData: _partsLoaded,
      fetch: () async {
        final Map<String, dynamic> data = await api.getJson('/api/parts');
        return asList(data['parts'])
            .map((Object? e) => Part.fromJson(asMap(e)))
            .where((Part p) => p.id.isNotEmpty)
            .toList();
      },
      apply: (List<Part> list) {
        _parts = list;
        _partsLoaded = true;
        _reconcileCart();
      },
      report: (bool loading, String? error) {
        _partsLoading = loading;
        _partsError = error;
      },
    ).whenComplete(() {
      if (identical(_partsLoadFuture, request)) _partsLoadFuture = null;
    });
    _partsLoadFuture = request;
    return request;
  }

  Future<void> loadWorkshops({bool silent = false}) {
    final Future<void>? inFlight = _workshopsLoadFuture;
    if (inFlight != null) return inFlight;
    late final Future<void> request;
    request = _runLoad<List<WorkshopDirectoryItem>>(
      silent: silent,
      allowGuest: true,
      hasData: _workshopsLoaded,
      fetch: () async {
        final Map<String, dynamic> data = await api.getJson('/api/workshops', auth: false);
        return asList(data['workshops'])
            .map((Object? e) => WorkshopDirectoryItem.fromJson(asMap(e)))
            .where((WorkshopDirectoryItem w) => w.name.isNotEmpty && w.phone.isNotEmpty)
            .toList();
      },
      apply: (List<WorkshopDirectoryItem> list) {
        _workshops = list;
        _workshopsLoaded = true;
      },
      report: (bool loading, String? error) {
        _workshopsLoading = loading;
        _workshopsError = error;
      },
    ).whenComplete(() {
      if (identical(_workshopsLoadFuture, request)) _workshopsLoadFuture = null;
    });
    _workshopsLoadFuture = request;
    return request;
  }

  // ---------------------------------------------------------------- cart

  /// Adds one unit. Returns a message when it cannot be added, otherwise null.
  String? addToCart(Part part) {
    if (!isSignedIn) return 'سجّل الدخول أولاً لإضافة القطع إلى السلة.';
    if (!part.inStock) {
      return 'هذه القطعة غير متوفرة حالياً.';
    }
    final int current = _cart[part.id] ?? 0;
    if (current >= part.maxOrderQty) {
      return 'وصلت إلى أقصى كمية متاحة من هذه القطعة.';
    }
    if (current == 0 && _cart.length >= maxCartLines) {
      return 'لا يمكن إضافة أكثر من $maxCartLines صنفاً في الطلب الواحد.';
    }
    _cart[part.id] = current + 1;
    _cartNotice = null;
    _persistCart();
    notifyListeners();
    return null;
  }

  void decrementCart(String partId) {
    if (!isSignedIn) return;
    final int current = _cart[partId] ?? 0;
    if (current <= 1) {
      _cart.remove(partId);
    } else {
      _cart[partId] = current - 1;
    }
    _persistCart();
    notifyListeners();
  }

  void removeFromCart(String partId) {
    if (!isSignedIn) return;
    if (_cart.remove(partId) != null) {
      _persistCart();
      notifyListeners();
    }
  }

  void clearCart() {
    if (!isSignedIn) return;
    if (_cart.isEmpty && _cartNotice == null) {
      return;
    }
    _cart.clear();
    _cartNotice = null;
    _persistCart();
    notifyListeners();
  }

  void dismissCartNotice() {
    if (_cartNotice != null) {
      _cartNotice = null;
      notifyListeners();
    }
  }

  /// Drops cart entries whose part vanished or ran out, and lowers quantities to the stock on hand.
  void _reconcileCart() {
    if (_cart.isEmpty) {
      return;
    }
    final Map<String, Part> byId = <String, Part>{for (final Part p in _parts) p.id: p};
    bool changed = false;
    for (final String id in List<String>.from(_cart.keys)) {
      final Part? part = byId[id];
      final int qty = _cart[id] ?? 0;
      if (part == null || !part.inStock) {
        _cart.remove(id);
        changed = true;
      } else if (qty > part.maxOrderQty) {
        _cart[id] = part.maxOrderQty;
        changed = true;
      }
    }
    if (changed) {
      _cartNotice = 'تم تحديث السلة حسب القطع المتوفرة حالياً في المخزون.';
      _persistCart();
    }
  }

  void _persistCart() {
    final AppUser? current = _user;
    if (current == null) {
      return;
    }
    final String? payload = _cart.isEmpty
        ? null
        : jsonEncode(<String, dynamic>{'uid': current.id, 'items': _cart});
    _cartWrites = _cartWrites.then((_) async {
      try {
        if (payload == null) {
          await store.delete(cartKey);
        } else {
          await store.write(cartKey, payload);
        }
      } catch (_) {
        // Saving the cart is best effort; the in-memory cart is unaffected.
      }
    });
  }

  Future<void> _restoreCart() async {
    final AppUser? current = _user;
    if (current == null) {
      return;
    }
    final String? saved = await _safeRead(cartKey);
    if (saved == null || saved.isEmpty) {
      return;
    }
    try {
      final Object? decoded = jsonDecode(saved);
      if (decoded is! Map<String, dynamic>) {
        return;
      }
      if (asString(decoded['uid']) != current.id) {
        return; // this cart belongs to another account
      }
      final Map<String, dynamic> items = asMap(decoded['items']);
      _cart.clear();
      for (final MapEntry<String, dynamic> entry in items.entries) {
        final int? qty = asInt(entry.value);
        if (qty != null && qty > 0 && _cart.length < maxCartLines) {
          _cart[entry.key] = qty > maxLineQuantity ? maxLineQuantity : qty;
        }
      }
    } on FormatException {
      // A damaged saved cart is ignored.
    }
  }

  // ---------------------------------------------------------------- orders and special requests

  Future<void> loadOrders({bool silent = false}) {
    // Coalesce simultaneous refreshes/navigation requests into one authenticated API call.
    final Future<void>? inFlight = _ordersLoadFuture;
    if (inFlight != null) return inFlight;
    late final Future<void> request;
    request = _runLoad<List<Order>>(
      silent: silent,
      hasData: _ordersLoaded,
      fetch: () async {
        final Map<String, dynamic> data = await api.getJson('/api/orders');
        return asList(data['orders']).map((Object? e) => Order.fromJson(asMap(e))).toList();
      },
      apply: (List<Order> list) {
        _orders = list;
        _ordersLoaded = true;
      },
      report: (bool loading, String? error) {
        _ordersLoading = loading;
        _ordersError = error;
      },
    ).whenComplete(() {
      if (identical(_ordersLoadFuture, request)) _ordersLoadFuture = null;
    });
    _ordersLoadFuture = request;
    return request;
  }

  Future<void> loadNotifications({bool silent = false}) async {
    if (_user == null) return;
    final int epoch = _epoch;
    if (!silent) {
      _notificationsLoading = true;
      _notificationsError = null;
      notifyListeners();
    }
    try {
      final Map<String, dynamic> data = await api.getJson('/api/notifications');
      if (epoch != _epoch) return;
      _notifications = asList(data['notifications'])
          .map((Object? e) => UserNotification.fromJson(asMap(e))).toList();
      _notificationsError = null;
    } on ApiException catch (error) {
      if (epoch == _epoch && !silent) _notificationsError = error.message;
    } catch (_) {
      if (epoch == _epoch && !silent) _notificationsError = unexpectedMessage;
    }
    if (epoch == _epoch) {
      _notificationsLoading = false;
      notifyListeners();
    }
  }

  Future<void> markNotificationsRead() async {
    await _guard(() => api.postJson('/api/notifications', <String, dynamic>{'action': 'read_all'}));
    await loadNotifications(silent: true);
  }

  Future<void> cancelOrder(String orderId) async {
    await _guard(() => api.postJson('/api/orders/$orderId/cancel', <String, dynamic>{}));
    await loadOrders(silent: true);
    unawaited(loadDashboard(silent: true));
    unawaited(refreshProfile());
  }

  Future<void> requestMarketerPayout({
    required double amount,
    required String payoutDetails,
  }) async {
    await _guard(() => api.postJson('/api/marketer/payout', <String, dynamic>{
      'amount': amount,
      'payoutDetails': payoutDetails,
    }));
    await loadDashboard(silent: true);
  }

  Future<void> loadRequests({bool silent = false}) {
    return _runLoad<List<SpecialRequest>>(
      silent: silent,
      hasData: _requestsLoaded,
      fetch: () async {
        final Map<String, dynamic> data = await api.getJson('/api/special-requests');
        return asList(data['requests'])
            .map((Object? e) => SpecialRequest.fromJson(asMap(e)))
            .toList();
      },
      apply: (List<SpecialRequest> list) {
        _requests = list;
        _requestsLoaded = true;
      },
      report: (bool loading, String? error) {
        _requestsLoading = loading;
        _requestsError = error;
      },
    );
  }

  /// Sends the cart as an order. Prices and totals are computed by the server; only part ids and quantities are
  /// sent. Throws [ApiException] with a message for the user when the order is refused.
  String _newIdempotencyKey() {
    final Random random = Random.secure();
    final List<int> bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final String hex = bytes.map((int b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  Future<PlacedOrder> placeOrder({
    required String pay,
    String invoiceCurrency = 'USD',
    Uint8List? receipt,
    String? addressId,
    double cashbackUsed = 0,
    String? shamTransactionNumber,
    String? shamSenderName,
  }) async {
    final AppUser? current = _user;
    if (current == null) {
      throw const ApiException('يرجى تسجيل الدخول لإتمام الطلب');
    }
    final List<CartLine> lines = cartLines;
    if (lines.isEmpty) {
      throw const ApiException('السلة فارغة.');
    }
    if (current.isIndependentCustomer && cashbackUsed != 0) {
      throw const ApiException('العميل لا يستخدم رصيد الكاش باك.');
    }
    if (cashbackUsed < 0 || cashbackUsed > cartTotalAmount ||
        cashbackUsed > (current.isWorkshop ? (current.cashbackBalance ?? 0) : 0)) {
      throw const ApiException('قيمة الكاش باك غير صالحة أو الرصيد غير كافٍ.');
    }
    // Normalize full redemption here too, so non-UI callers cannot accidentally send COD with a zero balance due.
    final bool fullyCoveredByCashback =
        cashbackUsed > 0 && (cartTotalAmount - cashbackUsed).abs() < 0.005;
    final String effectivePay = fullyCoveredByCashback ? 'cashback' : pay;
    if (!payMethodsFor(current).contains(effectivePay) &&
        !(effectivePay == 'cashback' && current.isWorkshop)) {
      throw const ApiException('طريقة الدفع هذه غير متاحة لحسابك.');
    }
    final String cleanShamTx = (shamTransactionNumber ?? '').trim();
    final String cleanShamSender = (shamSenderName ?? '').trim();
    final bool needsShamTransfer = effectivePay == 'sham' && cartTotalAmount - cashbackUsed > 0;
    if (needsShamTransfer) {
      if (cleanShamTx.isEmpty) {
        throw const ApiException('يرجى إدخال رقم عملية شام كاش.');
      }
      if (cleanShamSender.isEmpty) {
        throw const ApiException('يرجى إدخال اسم المرسل في شام كاش.');
      }
      if (receipt == null || receipt.isEmpty) {
        throw const ApiException('يرجى إرفاق إشعار تحويل شام كاش.');
      }
    }
    if (receipt != null && receipt.length > maxImageBytes) {
      throw const ApiException('حجم الصورة يجب ألا يتجاوز 5 ميغابايت.');
    }
    if (addressId == null || addressId.trim().isEmpty) {
      throw const ApiException('يجب إضافة عنوان شحن محفوظ قبل تأكيد الطلب.');
    }

    final Map<String, int> items = <String, int>{
      for (final CartLine line in lines) line.part.id: line.qty,
    };
    final List<UploadFile> files = <UploadFile>[];
    if (needsShamTransfer && receipt != null) {
      files.add(
        UploadFile(
          field: 'receipt',
          bytes: receipt,
          filename: 'receipt.${imageExtension(receipt) ?? 'jpg'}',
        ),
      );
    }

    final String keyName = 'pending_order_key_${current.id}';
    String? idempotencyKey = await _safeRead(keyName);
    if (idempotencyKey == null || idempotencyKey.isEmpty) {
      idempotencyKey = _newIdempotencyKey();
      try {
        await store.write(keyName, idempotencyKey);
      } catch (_) {
        throw const ApiException('تعذر حفظ معرّف التأكيد بأمان. تحقق من مساحة التخزين وحاول مجدداً.');
      }
    }

    try {
      final Map<String, dynamic> data = await _guard(
        () => api.postMultipart(
          '/api/orders',
          fields: <String, String>{
            'items': jsonEncode(items),
            'pay': effectivePay,
            'invoiceCurrency': invoiceCurrency,
            'cashbackUsed': cashbackUsed.toStringAsFixed(2),
            'addressId': addressId.trim(),
            if (needsShamTransfer) ...<String, String>{
              'shamTransactionNumber': cleanShamTx,
              'shamSenderName': cleanShamSender,
            },
          },
          files: files,
          idempotencyKey: idempotencyKey,
        ),
      );
      final PlacedOrder placed = PlacedOrder.fromJson(data);
      await _safeDelete(keyName);
      clearCart();
      unawaited(loadOrders(silent: true));
      unawaited(refreshProfile());
      unawaited(loadDashboard(silent: true));
      return placed;
    } on ApiException catch (error) {
      if (error.statusCode == 409 && error.message.contains('عملة الفاتورة إلى الدولار')) {
        await loadSettings();
        await _safeDelete(keyName);
      } else if (error.statusCode == 400) {
        // A definitive rejection did not create the order; a changed checkout may use a fresh key.
        await _safeDelete(keyName);
        // Stock or availability changed: refresh the catalog so the cart reflects it.
        unawaited(loadParts(silent: true));
      } else if (error.statusCode != null && error.statusCode! >= 400 && error.statusCode! < 500) {
        await _safeDelete(keyName);
      }
      if (error.network) {
        // The request may have reached the server before the connection dropped; never silently resend it.
        throw ApiException(
          '${error.message}\nقد يكون الطلب وصل رغم ذلك، راجع «طلباتي» قبل إعادة المحاولة لتجنّب تكراره.',
          network: true,
          timedOut: error.timedOut,
        );
      }
      rethrow;
    }
  }

  /// Sends a special request (a part that is not in the catalog) with an optional photo.
  Future<void> submitSpecialRequest({
    required String brand,
    required String partName,
    String otherBrand = '',
    String partNumber = '',
    String notes = '',
    Uint8List? image,
  }) async {
    if (image != null && image.length > maxImageBytes) {
      throw const ApiException('حجم الصورة يجب ألا يتجاوز 5 ميغابايت.');
    }
    final List<UploadFile> files = <UploadFile>[];
    if (image != null && image.isNotEmpty) {
      files.add(
        UploadFile(
          field: 'image',
          bytes: image,
          filename: 'part.${imageExtension(image) ?? 'jpg'}',
        ),
      );
    }
    final AppUser? current = _user;
    if (current == null) throw const ApiException('يرجى تسجيل الدخول أولاً.');
    final String keyName = 'pending_special_request_key_${current.id}';
    String? idempotencyKey = await _safeRead(keyName);
    if (idempotencyKey == null || idempotencyKey.isEmpty) {
      idempotencyKey = _newIdempotencyKey();
      try {
        await store.write(keyName, idempotencyKey);
      } catch (_) {
        throw const ApiException('تعذر حفظ معرّف التأكيد بأمان. تحقق من مساحة التخزين وحاول مجدداً.');
      }
    }
    try {
      await _guard(
        () => api.postMultipart(
          '/api/special-requests',
          fields: <String, String>{
            'brand': brand,
            'otherBrand': otherBrand.trim(),
            'partName': partName.trim(),
            'partNumber': partNumber.trim(),
            'notes': notes.trim(),
          },
          files: files,
          idempotencyKey: idempotencyKey,
        ),
      );
      await _safeDelete(keyName);
    } on ApiException catch (error) {
      // Preserve the key on network/server uncertainty; release it only for a definitive client rejection.
      if (error.statusCode != null && error.statusCode! >= 400 && error.statusCode! < 500) {
        await _safeDelete(keyName);
      }
      rethrow;
    }
    unawaited(loadRequests(silent: true));
  }

  // ---------------------------------------------------------------- dashboards

  Future<void> loadDashboard({bool silent = false}) {
    final AppUser? current = _user;
    if (current == null) {
      return Future<void>.value();
    }
    if (current.isIndependentCustomer) {
      return loadOrders(silent: silent);
    }
    if (current.isMarketer) {
      return _runLoad<MarketerDashboard>(
        silent: silent,
        hasData: _marketerDashboard != null,
        fetch: () async =>
            MarketerDashboard.fromJson(await api.getJson('/api/marketer/dashboard')),
        apply: (MarketerDashboard value) {
          _marketerDashboard = value;
        },
        report: (bool loading, String? error) {
          _dashboardLoading = loading;
          _dashboardError = error;
        },
      );
    }
    return _runLoad<WorkshopDashboard>(
      silent: silent,
      hasData: _workshopDashboard != null,
      fetch: () async =>
          WorkshopDashboard.fromJson(await api.getJson('/api/workshop/dashboard')),
      apply: (WorkshopDashboard value) {
        _workshopDashboard = value;
        _mergeUser(value.userJson);
      },
      report: (bool loading, String? error) {
        _dashboardLoading = loading;
        _dashboardError = error;
      },
    );
  }

  // ---------------------------------------------------------------- profile

  /// Refreshes the saved account from GET /api/auth. Best effort: that endpoint answers "no user" for any
  /// problem, so an empty answer is ignored instead of being treated as a sign-out.
  Future<void> refreshProfile() async {
    final AppUser? current = _user;
    if (current == null) {
      return;
    }
    final int epoch = _epoch;
    try {
      final Map<String, dynamic> data = await api.getProfile();
      if (epoch != _epoch) {
        return;
      }
      final Object? fresh = data['user'];
      if (fresh is Map) {
        _mergeUser(asMap(fresh));
        notifyListeners();
      }
    } catch (_) {
      // Keep the cached account when the refresh fails.
    }
  }

  void _mergeUser(Map<String, dynamic> update) {
    final AppUser? current = _user;
    if (current == null) {
      return;
    }
    final AppUser merged = current.mergedWith(update);
    if (merged.id != current.id || !merged.isCustomer) {
      return;
    }
    _user = merged;
    unawaited(_safeWrite(userKey, jsonEncode(merged.toJson())));
  }

  /// Saves name, governorate and (optionally) a new password. A new password needs the current one (the server
  /// refuses PUT /api/auth otherwise) and makes the server replace the session token: the fresh one is adopted so
  /// the user stays signed in. Throws [ApiException] on failure.
  Future<void> updateProfile({
    required String name,
    required String city,
    String newPassword = '',
    String currentPassword = '',
  }) async {
    final Map<String, dynamic> body = <String, dynamic>{'name': name.trim()};
    if (city.trim().isNotEmpty) {
      body['city'] = city.trim();
    }
    if (newPassword.isNotEmpty) {
      if (currentPassword.isEmpty) {
        throw const ApiException('أدخل كلمة المرور الحالية.');
      }
      body['newPassword'] = newPassword;
      body['currentPassword'] = currentPassword;
    }
    final Map<String, dynamic> data = newPassword.isNotEmpty
        ? await _rotatingSession(() => _guard(() => api.putProfile(body)))
        : await _guard(() => api.putProfile(body));
    final Object? fresh = data['user'];
    if (fresh is Map) {
      _mergeUser(asMap(fresh));
    }
    notifyListeners();
  }

  Future<void> loadAvatar() async {
    final int epoch = _epoch;
    try {
      final Uint8List? bytes = await api.fetchAvatar();
      if (epoch != _epoch) {
        return;
      }
      _avatarBytes = bytes;
      notifyListeners();
    } catch (_) {
      // The initials are shown instead of a photo.
    }
  }

  /// Uploads a new profile photo (JPEG, at most 1.5 MB). Throws [ApiException] on failure.
  Future<void> uploadAvatar(Uint8List jpegBytes) async {
    if (!isJpegBytes(jpegBytes)) {
      throw const ApiException('صيغة الصورة غير مدعومة، اختر صورة بصيغة JPG.');
    }
    if (jpegBytes.length > maxAvatarBytes) {
      throw const ApiException('حجم الصورة كبير جداً. اختر صورة أصغر.');
    }
    await _guard(() => api.uploadAvatar(jpegBytes));
    _avatarBytes = jpegBytes;
    notifyListeners();
  }

  // ---------------------------------------------------------------- addresses

  Future<void> loadAddresses({bool silent = false}) {
    bool ready = true;
    return _runLoad<List<SavedAddress>>(
      silent: silent,
      hasData: _addressesLoaded,
      fetch: () async {
        final Map<String, dynamic> data = await api.getJson('/api/account/addresses');
        ready = data['ready'] != false;
        return asList(data['addresses'])
            .map((Object? e) => SavedAddress.fromJson(asMap(e)))
            .where((SavedAddress a) => a.id.isNotEmpty)
            .toList();
      },
      apply: (List<SavedAddress> list) {
        _addresses = list;
        _addressesLoaded = true;
        _addressesReady = ready;
      },
      report: (bool loading, String? error) {
        _addressesLoading = loading;
        _addressesError = error;
      },
    );
  }

  /// Creates ([id] null) or updates a saved address. Throws [ApiException] with a message for the user.
  Future<void> saveAddress({
    String? id,
    required String label,
    String governorate = '',
    String area = '',
    String street = '',
    String details = '',
    String phone = '',
    bool makeDefault = false,
  }) async {
    final Map<String, dynamic> body = <String, dynamic>{
      'label': label.trim(),
      'governorate': governorate.trim(),
      'area': area.trim(),
      'street': street.trim(),
      'details': details.trim(),
      'phone': phone.trim(),
      if (makeDefault) 'isDefault': true,
    };
    if (id == null) {
      final AppUser? current = _user;
      if (current == null) throw const ApiException('يرجى تسجيل الدخول أولاً.');
      final String keyName = 'pending_address_key_${current.id}';
      String? key = await _safeRead(keyName);
      if (key == null || key.isEmpty) {
        key = _newIdempotencyKey();
        try {
          await store.write(keyName, key);
        } catch (_) {
          throw const ApiException('تعذر حفظ معرّف التأكيد بأمان. حاول مجدداً.');
        }
      }
      await _guard(() => api.postJson('/api/account/addresses', body, idempotencyKey: key));
      await _safeDelete(keyName);
    } else {
      await _guard(() => api.putJson('/api/account/addresses/$id', body));
    }
    await loadAddresses(silent: true);
  }

  Future<void> deleteAddress(String id) async {
    await _guard(() => api.deleteJson('/api/account/addresses/$id'));
    if (_checkoutAddressId == id) {
      _checkoutAddressId = null;
    }
    await loadAddresses(silent: true);
  }

  Future<void> setDefaultAddress(String id) async {
    await _guard(
      () => api.putJson('/api/account/addresses/$id', <String, dynamic>{'isDefault': true}),
    );
    await loadAddresses(silent: true);
  }

  /// Picks the address attached to the next order (the cart's address chooser).
  void selectCheckoutAddress(String? id) {
    if (id != _checkoutAddressId) {
      _checkoutAddressId = id;
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------- vehicles

  Future<void> loadVehicles({bool silent = false}) {
    bool ready = true;
    return _runLoad<List<SavedVehicle>>(
      silent: silent,
      hasData: _vehiclesLoaded,
      fetch: () async {
        final Map<String, dynamic> data = await api.getJson('/api/account/vehicles');
        ready = data['ready'] != false;
        return asList(data['vehicles'])
            .map((Object? e) => SavedVehicle.fromJson(asMap(e)))
            .where((SavedVehicle v) => v.id.isNotEmpty)
            .toList();
      },
      apply: (List<SavedVehicle> list) {
        _vehicles = list;
        _vehiclesLoaded = true;
        _vehiclesReady = ready;
      },
      report: (bool loading, String? error) {
        _vehiclesLoading = loading;
        _vehiclesError = error;
      },
    );
  }

  /// Creates ([id] null) or updates a registered vehicle. Throws [ApiException] with a message for the user.
  Future<void> saveVehicle({
    String? id,
    required String vin,
    String name = '',
    String make = '',
    String model = '',
    int? year,
    String notes = '',
  }) async {
    final Map<String, dynamic> body = <String, dynamic>{
      'vin': vin.trim(),
      'name': name.trim(),
      'make': make.trim(),
      'model': model.trim(),
      'year': year,
      'notes': notes.trim(),
    };
    if (id == null) {
      final AppUser? current = _user;
      if (current == null) throw const ApiException('يرجى تسجيل الدخول أولاً.');
      final String keyName = 'pending_vehicle_key_${current.id}';
      String? key = await _safeRead(keyName);
      if (key == null || key.isEmpty) {
        key = _newIdempotencyKey();
        try {
          await store.write(keyName, key);
        } catch (_) {
          throw const ApiException('تعذر حفظ معرّف التأكيد بأمان. حاول مجدداً.');
        }
      }
      await _guard(() => api.postJson('/api/account/vehicles', body, idempotencyKey: key));
      await _safeDelete(keyName);
    } else {
      await _guard(() => api.putJson('/api/account/vehicles/$id', body));
    }
    await loadVehicles(silent: true);
  }

  Future<void> deleteVehicle(String id) async {
    await _guard(() => api.deleteJson('/api/account/vehicles/$id'));
    await loadVehicles(silent: true);
  }

  /// Opens the catalog tab with [query] typed in its search box (a scanned or saved VIN, for example). The catalog's
  /// own search does the work: there is no second search engine.
  void searchCatalogFor(String query) {
    final String text = query.trim();
    if (_user == null || text.isEmpty) {
      return;
    }
    _pendingCatalogQuery = text;
    selectTab(tabCatalog);
    notifyListeners();
  }

  /// Returns the requested search once and forgets it (called by the catalog tab).
  String? takePendingCatalogQuery() {
    final String? query = _pendingCatalogQuery;
    _pendingCatalogQuery = null;
    return query;
  }

  // ---------------------------------------------------------------- account data, password, deletion

  /// Changes the password; the current one must be right. The server then replaces the session token (the old one
  /// stops working) and returns the new one as `accessToken`: it is adopted here so the user stays signed in.
  /// Throws [ApiException] with a message for the user.
  Future<void> changePassword({required String currentPassword, required String newPassword}) async {
    await _rotatingSession(
      () => _guard(
        () => api.postJson('/api/account/password', <String, dynamic>{
          'currentPassword': currentPassword,
          'newPassword': newPassword,
        }),
      ),
    );
  }

  /// Runs a call after which the server hands out a new session token (`accessToken` in the answer) and adopts it
  /// (same storage as sign-in). Without `accessToken` in the answer nothing changes. While the call is in flight a
  /// 401 given to another request (the background refreshes) is held back, because the old token may already be
  /// replaced; it is only acted on afterwards, when no new token arrived.
  Future<Map<String, dynamic>> _rotatingSession(Future<Map<String, dynamic>> Function() call) async {
    final int epoch = _epoch;
    bool adopted = false;
    _tokenRotations++;
    try {
      final Map<String, dynamic> data = await call();
      adopted = await _adoptAccessToken(data, epoch);
      return data;
    } finally {
      _tokenRotations--;
      if (_tokenRotations == 0) {
        final bool held = _unauthorizedHeld;
        _unauthorizedHeld = false;
        if (held && !adopted) {
          _handleUnauthorized();
        }
      }
    }
  }

  /// Stores the `accessToken` of an answer as the session token. Returns false when there is none, or when the
  /// session it belonged to has ended meanwhile (a token must never be written back after sign-out).
  Future<bool> _adoptAccessToken(Map<String, dynamic> data, int epoch) async {
    if (kIsWeb) {
      // The server rotates the HttpOnly cookie in the response; the browser sends it automatically.
      return epoch == _epoch && _user != null;
    }
    final Object? token = data['accessToken'];
    if (token is! String || token.isEmpty || epoch != _epoch || _user == null) {
      return false;
    }
    api.token = token;
    await _safeWrite(tokenKey, token);
    return true;
  }

  /// Adds the FIRST password of an account that has none (made with e-mail): no current password is asked for.
  /// The server refuses it once a password exists. Like a change, it replaces the session token. Throws [ApiException].
  Future<void> addPassword({required String newPassword}) async {
    await _rotatingSession(
      () => _guard(() => api.postJson('/api/account/password', <String, dynamic>{'newPassword': newPassword})),
    );
    _mergeUser(<String, dynamic>{'has_password': true});
    notifyListeners();
  }

  /// "Forgot my password" for a user who is signed in: an SMS code goes to the phone number of the account. Needs a
  /// saved phone (the caller checks [AppUser.hasPhone]). Returns the server's message.
  Future<String> requestPasswordRecovery() async {
    final Map<String, dynamic> data = await _guard(
      () => api.postJson('/api/account/password', <String, dynamic>{'mode': 'forgot-request'}),
    );
    return asString(data['message'], 'تم إرسال رمز التحقق برسالة نصية إلى رقمك.');
  }

  /// Checks the code and sets the new password. This device stays signed in (the server returns a new token).
  Future<void> confirmPasswordRecovery({required String code, required String newPassword}) async {
    await _rotatingSession(
      () => _guard(
        () => api.postJson('/api/account/password', <String, dynamic>{
          'mode': 'forgot-confirm',
          'code': toWesternDigits(code).trim(),
          'newPassword': newPassword,
        }),
      ),
    );
    _mergeUser(<String, dynamic>{'has_password': true});
    notifyListeners();
  }

  /// Step 1 of adding or changing the phone number: a code is sent to the NEW number by SMS. The current password is
  /// asked for only when the account has one (an account made with e-mail has none). Returns the server's message.
  Future<String> requestPhoneChange({required String newPhone, String currentPassword = ''}) async {
    final Map<String, dynamic> data = await _guard(
      () => api.postJson('/api/account/phone', <String, dynamic>{
        'mode': 'request',
        'newPhone': canonicalPhone(newPhone),
        if (currentPassword.isNotEmpty) 'currentPassword': currentPassword,
      }),
    );
    return asString(data['message'], 'تم إرسال رمز التحقق إلى الرقم الجديد برسالة نصية');
  }

  /// Step 2: the code is checked, the number is changed and the session token is replaced (it carries the phone).
  Future<void> confirmPhoneChange({required String newPhone, required String code}) async {
    final Map<String, dynamic> data = await _rotatingSession(
      () => _guard(
        () => api.postJson('/api/account/phone', <String, dynamic>{
          'mode': 'confirm',
          'newPhone': canonicalPhone(newPhone),
          'code': toWesternDigits(code).trim(),
        }),
      ),
    );
    final Object? fresh = data['user'];
    if (fresh is Map) {
      _mergeUser(asMap(fresh));
    }
    notifyListeners();
    // A marketer's invitation link appears once the phone is confirmed: reload the dashboard.
    if (_user?.isMarketer ?? false) {
      unawaited(loadDashboard(silent: true));
    }
  }

  Future<void> loadDeletion({bool silent = false}) async {
    if (_user == null) {
      return;
    }
    final int epoch = _epoch;
    try {
      final Map<String, dynamic> data = await api.getJson('/api/account/deletion');
      if (epoch != _epoch) {
        return;
      }
      final Object? request = data['request'];
      _deletion = request is Map ? DeletionRequest.fromJson(asMap(request)) : null;
      _deletionLoaded = true;
      notifyListeners();
    } catch (_) {
      // Quiet: the profile simply shows no countdown when this cannot be read.
    }
  }

  /// Sends a one-time deletion confirmation code to the account phone through MsgPlus SMS.
  Future<String> sendAccountDeletionCode() async {
    final Map<String, dynamic> data = await _guard(
      () => api.postJson('/api/account/deletion', <String, dynamic>{'action': 'send-code'}),
    );
    _deletionOtpToken = asString(data['otpToken']);
    if (_deletionOtpToken == null || _deletionOtpToken!.isEmpty) {
      throw const ApiException('لم يرجع الخادم رمز تحقق صالحاً. حاول مجدداً.');
    }
    return asString(data['message'], 'تم إرسال رمز التحقق برسالة SMS إلى رقم هاتفك.');
  }

  /// Confirms the SMS code and starts the existing 30-day deletion countdown.
  Future<void> confirmAccountDeletion(String code) async {
    final String token = _deletionOtpToken ?? '';
    if (token.isEmpty) throw const ApiException('اطلب رمز SMS جديداً أولاً.');
    final Map<String, dynamic> data = await _guard(
      () => api.postJson('/api/account/deletion', <String, dynamic>{
        'action': 'confirm-code',
        'code': code.trim(),
        'otpToken': token,
      }),
    );
    _deletionOtpToken = null;
    final Object? request = data['request'];
    _deletion = request is Map ? DeletionRequest.fromJson(asMap(request)) : null;
    _deletionLoaded = true;
    notifyListeners();
  }

  /// Cancels the pending deletion (possible until the 30 days end).
  Future<void> cancelAccountDeletion() async {
    await _guard(() => api.deleteJson('/api/account/deletion'));
    _deletion = null;
    _deletionLoaded = true;
    notifyListeners();
  }

  // ---------------------------------------------------------------- forgot password (no session)

  /// Asks for an SMS recovery code. The answer is the same whether or not the number is registered.
  Future<String> requestPasswordReset({required String role, required String phone}) async {
    final Map<String, dynamic> data = await _guard(
      () => api.postJson(
        '/api/password-reset/user',
        <String, dynamic>{'mode': 'request', 'role': role, 'phone': phone.trim()},
        auth: false,
      ),
    );
    return asString(data['message'], 'إن كان الرقم مسجلاً لدينا فسيصلك رمز التحقق برسالة نصية خلال دقيقة.');
  }

  /// Checks the code and sets the new password. The user then signs in with it.
  Future<String> confirmPasswordReset({
    required String role,
    required String phone,
    required String code,
    required String newPassword,
  }) async {
    final Map<String, dynamic> data = await _guard(
      () => api.postJson(
        '/api/password-reset/user',
        <String, dynamic>{
          'mode': 'confirm',
          'role': role,
          'phone': phone.trim(),
          'code': toWesternDigits(code).trim(),
          'newPassword': newPassword,
        },
        auth: false,
      ),
    );
    return asString(data['message'], 'تم تغيير كلمة المرور. سجّل الدخول بكلمة المرور الجديدة.');
  }

  // ---------------------------------------------------------------- foreground refresh

  /// Quietly refreshes what is on screen when the app returns to the foreground (at most every 30 seconds).
  void refreshOnResume() {
    if (_user == null) {
      return;
    }
    final DateTime now = DateTime.now();
    final DateTime? last = _lastResumeRefresh;
    if (last != null && now.difference(last) < const Duration(seconds: 30)) {
      return;
    }
    _lastResumeRefresh = now;
    unawaited(loadSettings());
    unawaited(loadParts(silent: true));
    unawaited(loadWorkshops(silent: true));
    if (_ordersLoaded) {
      unawaited(loadOrders(silent: true));
    }
    if (_requestsLoaded) {
      unawaited(loadRequests(silent: true));
    }
    if (dashboardLoaded) {
      unawaited(loadDashboard(silent: true));
    }
    unawaited(loadNotifications(silent: true));
  }

  // ---------------------------------------------------------------- storage guards

  Future<String?> _safeRead(String key) async {
    try {
      return await store.read(key);
    } catch (_) {
      return null;
    }
  }

  Future<void> _safeWrite(String key, String value) async {
    try {
      await store.write(key, value);
    } catch (_) {
      // Local storage is best effort; the session still works for this run.
    }
  }

  Future<void> _safeDelete(String key) async {
    try {
      await store.delete(key);
    } catch (_) {
      // Nothing more can be done if the keystore refuses.
    }
  }
}

/// Gives every screen access to the [AppState]; widgets that call [AppScope.of] rebuild when it changes.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
      : super(notifier: state);

  static AppState of(BuildContext context) {
    final AppScope? scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope is missing above this widget');
    return scope!.notifier!;
  }

  /// Reads the state without subscribing to its changes (use inside callbacks).
  static AppState read(BuildContext context) {
    final AppScope? scope = context.getInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope is missing above this widget');
    return scope!.notifier!;
  }
}
