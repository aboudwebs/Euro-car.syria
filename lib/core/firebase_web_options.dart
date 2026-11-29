import 'package:firebase_core/firebase_core.dart';

const String _apiKey = String.fromEnvironment('FIREBASE_WEB_API_KEY');
const String _appId = String.fromEnvironment('FIREBASE_WEB_APP_ID');
const String _authDomain = String.fromEnvironment('FIREBASE_WEB_AUTH_DOMAIN');
const String _messagingSenderId = String.fromEnvironment('FIREBASE_WEB_MESSAGING_SENDER_ID');
const String _projectId = String.fromEnvironment('FIREBASE_WEB_PROJECT_ID');
const String _storageBucket = String.fromEnvironment('FIREBASE_WEB_STORAGE_BUCKET');

/// Firebase web configuration is public client metadata, not a server secret.
/// The app remains usable with phone/password when these values have not been supplied yet.
Future<void> initializeFirebaseWebIfConfigured() async {
  if (Firebase.apps.isNotEmpty) return;

  // GitHub Actions variables can accidentally contain copied spaces/newlines.
  // Whitespace (including an encoded space) makes Firebase's auth iframe URL invalid.
  final apiKey = _apiKey.trim();
  final appId = _appId.trim();
  final authDomain = _authDomain.replaceAll(RegExp(r'\\s|%20', caseSensitive: false), '');
  final messagingSenderId = _messagingSenderId.trim();
  final projectId = _projectId.trim();
  final storageBucket = _storageBucket.trim();

  final values = <String>[
    apiKey,
    appId,
    authDomain,
    messagingSenderId,
    projectId,
    storageBucket,
  ];
  if (values.any((value) => value.isEmpty)) return;

  await Firebase.initializeApp(
    options: FirebaseOptions(
      apiKey: apiKey,
      appId: appId,
      authDomain: authDomain,
      messagingSenderId: messagingSenderId,
      projectId: projectId,
      storageBucket: storageBucket,
    ),
  );
}
