// Static configuration and reference data shared by the whole app.
//
// Anything that mirrors the web app (brand lists, governorates, limits) is kept here in one place so the
// two clients stay consistent. The server remains the authority for every rule below.

import 'package:flutter/foundation.dart' show kIsWeb, kReleaseMode;

const String googleServerClientId = String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');

/// The production API (HTTPS). Release builds never talk to anything else than an https:// URL.
const String defaultApiBase = 'https://control-panel-euro-cars.onrender.com';

/// Public policy and external account-deletion pages required for store disclosure.
const String privacyPolicyUrl = 'https://euro-car-privacy-policy.onrender.com/';
const String accountDeletionUrl = 'https://euro-car-privacy-policy.onrender.com/delete-account/';

/// Base URL as configured at build time. Override per build with --dart-define=EURO_API_URL=https://example.com
const String configuredApiBase = String.fromEnvironment('EURO_API_URL', defaultValue: defaultApiBase);

/// True for an absolute https:// URL with a host.
bool isHttpsUrl(String url) {
  final Uri? uri = Uri.tryParse(url.trim());
  return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
}

/// The API base URL to use. In a release build a URL that is not https:// (a mistyped --dart-define, plain http) is
/// ignored and [defaultApiBase] is used instead, so no request, token or password can ever travel over plain http.
/// Debug and profile builds may still point at http://localhost or http://10.0.2.2 (the Android emulator's host).
String resolveApiBase(String configured, {required bool release}) {
  final String url = configured.trim();
  if (release && !isHttpsUrl(url)) {
    return defaultApiBase;
  }
  return url.isEmpty ? defaultApiBase : url;
}

/// The PWA is served by the same Next.js origin as its API. This keeps HttpOnly session cookies
/// first-party in Safari and avoids cross-origin credentialed requests. Native clients retain the
/// configured production API URL unchanged.
final String apiBase = kIsWeb
    ? Uri.base.origin
    : resolveApiBase(configuredApiBase, release: kReleaseMode);

/// Shortest NEW password (registration, password reset, password change). The server enforces the same 8.
const int minNewPasswordLength = 8;

/// Sign-in still accepts the old 4-character minimum so accounts created under the previous rule can log in.
const int minLoginPasswordLength = 4;

const String developerUrl = 'https://aboudweb.onrender.com';

/// The hosted API sleeps when idle (cold start), so requests get a generous timeout.
const Duration requestTimeout = Duration(seconds: 60);
const Duration uploadTimeout = Duration(seconds: 120);

/// Limits enforced by the API (see app/api/orders/route.ts and lib/uploads.ts).
const int maxLineQuantity = 100;
const int maxCartLines = 50;
const int maxImageBytes = 5 * 1024 * 1024;
const int maxAvatarBytes = 1536 * 1024;

/// Stock level at or below which a part is shown as "limited quantity" (LOW_STOCK_THRESHOLD in lib/status.ts).
const int lowStockThreshold = 5;

/// Days a workshop has to repay debt, counted from its last debit entry.
const int debtWindowDays = 30;

const String otherLabel = 'أخرى';

/// Car brands accepted by POST /api/special-requests (BRANDS in lib/data.ts). Order matters for display.
const List<String> carBrands = <String>[
  'Mercedes-Benz',
  'BMW',
  'Audi',
  'Range Rover',
  'Volkswagen',
];

class BrandShowcaseItem {
  const BrandShowcaseItem({required this.name, required this.assetPath});

  final String name;
  final String assetPath;
}

/// The 6 car brands featured on the Home Screen 3x2 grid.
const List<BrandShowcaseItem> homeBrands = <BrandShowcaseItem>[
  BrandShowcaseItem(name: 'Mercedes-Benz', assetPath: 'assets/images/brands/mercedes_benz.png'),
  BrandShowcaseItem(name: 'BMW', assetPath: 'assets/images/brands/bmw.png'),
  BrandShowcaseItem(name: 'Audi', assetPath: 'assets/images/brands/audi.png'),
  BrandShowcaseItem(name: 'Range Rover', assetPath: 'assets/images/brands/range_rover.png'),
  BrandShowcaseItem(name: 'Volkswagen', assetPath: 'assets/images/brands/volkswagen.png'),
  BrandShowcaseItem(name: 'Jaguar', assetPath: 'assets/images/brands/jaguar.png'),
];

/// Brands a workshop can pick as its specialty when registering (AVAILABLE_BRANDS in app/login/page.tsx).
const List<String> specialtyBrands = <String>[
  'Mercedes-Benz',
  'BMW',
  'Audi',
  'Volkswagen',
  'Range Rover',
  'Porsche',
  otherLabel,
];

/// Syrian governorates (same list as the web registration and account pages).
const List<String> governorates = <String>[
  'دمشق',
  'ريف دمشق',
  'حلب',
  'حمص',
  'حماة',
  'اللاذقية',
  'طرطوس',
  'إدلب',
  'دير الزور',
  'الرقة',
  'الحسكة',
  'درعا',
  'السويداء',
  'القنيطرة',
];

/// Governorate preselected on the registration form (same default as the web).
const String defaultGovernorate = 'حلب';

/// Company details shown on the About page (address and contact).
const String companyAddressAr = 'إدلب، سرمدا';
const String companyAddressEn = 'Idlib, Sarmada';
const String companyNameAr = 'شركة اليورو';

/// Social pages shown as the two icons of the About page.
const String instagramUrl = 'https://www.instagram.com/36ue/';
const String tiktokUrl = 'https://www.tiktok.com/@9b2q6?_r=1&_t=ZS-9AwFs016GP6';

/// Sham Cash receiving account (shown in the cart so the customer can pay before attaching the receipt).
const String shamCashAccountName = 'شركة اليورو';
const String shamCashAccountAddress = 'a0033150665cd147ba987857dc01c61c';
const String shamCashQrAsset = 'assets/images/sham_cash_qr.png';

/// Days an account stays recoverable after the user asks to delete it (the server enforces the same 30 days).
const int accountDeletionGraceDays = 30;

/// Popular classes / series / models for each of the 6 supported European brands.
const Map<String, List<String>> vehicleModelsByBrand = <String, List<String>>{
  'Mercedes-Benz': <String>[
    'C-Class',
    'E-Class',
    'S-Class',
    'A-Class',
    'B-Class',
    'CLA',
    'CLS',
    'GLA',
    'GLB',
    'GLC',
    'GLE',
    'GLS',
    'G-Class',
    'ML-Class',
    'SL',
    'Vito',
    'V-Class',
    'Sprinter',
  ],
  'BMW': <String>[
    '1 Series',
    '2 Series',
    '3 Series',
    '4 Series',
    '5 Series',
    '6 Series',
    '7 Series',
    '8 Series',
    'X1',
    'X2',
    'X3',
    'X4',
    'X5',
    'X6',
    'X7',
    'Z4',
    'M3',
    'M4',
    'M5',
  ],
  'Audi': <String>[
    'A1',
    'A3',
    'A4',
    'A5',
    'A6',
    'A7',
    'A8',
    'Q2',
    'Q3',
    'Q5',
    'Q7',
    'Q8',
    'TT',
    'RS6',
    'e-tron',
  ],
  'Range Rover': <String>[
    'Range Rover',
    'Range Rover Sport',
    'Range Rover Velar',
    'Range Rover Evoque',
    'Defender',
    'Discovery',
    'Discovery Sport',
  ],
  'Volkswagen': <String>[
    'Golf',
    'Passat',
    'Tiguan',
    'Touareg',
    'Polo',
    'Jetta',
    'Arteon',
    'T-Roc',
    'Amarok',
    'Caddy',
    'Transporter',
  ],
  'Jaguar': <String>[
    'XE',
    'XF',
    'XJ',
    'F-Pace',
    'E-Pace',
    'I-Pace',
    'F-Type',
  ],
};

/// Returns preset models for [brand], or all popular models if [brand] is empty or custom.
List<String> vehicleModelsForBrand(String brand) {
  final String clean = brand.trim();
  final List<String>? exact = vehicleModelsByBrand[clean];
  if (exact != null) return exact;
  if (clean.isEmpty) {
    return <String>[
      for (final List<String> list in vehicleModelsByBrand.values) ...list,
    ];
  }
  return const <String>[];
}

const Map<String, int> _modelMinYear = <String, int>{
  'CLA': 2013,
  'GLA': 2014,
  'GLB': 2019,
  'GLC': 2015,
  'GLE': 2015,
  'GLS': 2016,
  '2 Series': 2014,
  '4 Series': 2013,
  '8 Series': 2018,
  'X2': 2018,
  'X4': 2014,
  'X7': 2019,
  'Q2': 2016,
  'Q8': 2018,
  'e-tron': 2019,
  'Range Rover Velar': 2017,
  'Range Rover Evoque': 2011,
  'Arteon': 2017,
  'T-Roc': 2017,
  'XE': 2015,
  'F-Pace': 2016,
  'E-Pace': 2017,
  'I-Pace': 2018,
  'F-Type': 2013,
};

/// Manufacturing years (descending from 2026) tailored to the selected [brand] and [model].
List<String> vehicleYearsForSelection(String brand, String model) {
  final int minYear = _modelMinYear[model.trim()] ?? 2000;
  return <String>[
    for (int year = 2026; year >= minYear; year--) '$year',
  ];
}
