# EURO iOS readiness audit

Repository: `aboudwebs/Euro-car.syria`
Audited branch: `main`
Purpose: prepare and validate the existing Flutter app for iOS before the external Apple Developer account is available.

## Findings confirmed in source

- The Flutter app already has an Apple provider call in `lib/core/firebase_identity.dart` using Firebase Auth's `OAuthProvider('apple.com')`.
- The unified authentication screen already routes the Apple sign-in action to that method.
- The repository currently has no `ios/` directory, no Xcode project, no iOS entitlements, and no `GoogleService-Info.plist`.
- The Firebase Android configuration identifies project `euro-cars-9455f`; the Android package is `com.eurocars.euro_cars`. This does **not** prove that an iOS Bundle ID has been registered or that the same identifier is available in Apple Developer.
- The existing push-notification initialization configures Android local notifications only. iOS notification permission, APNs credentials, and iOS notification presentation still need a separate validation/configuration pass.
- The existing Apple sign-in implementation is a Firebase OAuth-provider flow. It must be tested on a real iPhone after Firebase's Apple provider and Apple Developer identifiers/keys are configured.

## Safe preflight added

The `iOS preflight (unsigned)` GitHub Actions workflow generates a temporary iOS host project on a macOS runner, resolves CocoaPods, runs Dart analysis and tests, then attempts a release iOS compile without signing. It uploads the generated iOS project and unsigned app as a short-lived artifact.

This workflow deliberately does not:
- create or claim an Apple Bundle ID;
- create signing certificates or provisioning profiles;
- embed Apple private keys or Firebase configuration secrets;
- produce an App Store-ready IPA or submit anything to App Store Connect.

## Required before device testing / distribution

1. Confirm the final iOS Bundle ID with the account holder and check its availability in that Apple Developer team. Candidate only: `com.eurocars.euro_cars` (not yet verified or registered).
2. Register the iOS app in Firebase project `euro-cars-9455f` using that exact Bundle ID and obtain its `GoogleService-Info.plist`.
3. Configure the Firebase Authentication Apple provider with the Apple Service ID, Team ID, Key ID, and private key through a secure channel. Do not commit the `.p8` private key.
4. Enable Sign in with Apple capability for the App ID and configure the required Service ID / return URL exactly as Firebase specifies.
5. Add the Apple capability and matching entitlements to the generated Xcode Runner target.
6. Configure APNs authentication key in Firebase Cloud Messaging, then implement and test iOS notification permission, APNs registration, foreground presentation, and notification tap handling.
7. Confirm iOS deployment target against the resolved plugin podspecs and the actual macOS build result.
8. Add App Store icons, launch/splash assets, display name, privacy usage strings for camera/photos/location/notifications as applicable, and review permission prompts.
9. After team access is granted, create the distribution certificate and provisioning profile (or use automatic signing), then build and validate a signed archive/IPA.

## Important handoff rule

Do not send an unsigned build or a generated temporary project as the final release. The account holder's Team ID, registered Bundle ID, Firebase iOS app configuration, Apple Sign-In credentials, and signing setup must all agree before the final signed build.
