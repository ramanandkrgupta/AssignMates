# AssignMates

AssignMates connects students with writers for assignments, practical files and engineering drawings (A4 pages and Ed Sheets). It currently operates in Indore and Bhopal.

One Flutter app serves three roles: **student**, **writer** and **admin**. The app picks the home screen from the user's `role` in Firestore.

- Android package: `in.notesmates.assignmates`
- Flutter 3.35.6 / Dart 3.9.2
- Backend: Firebase (Auth, Firestore, Cloud Messaging), Cloudinary for files, Razorpay for payments

## Documentation

| Read this | To learn |
|---|---|
| [docs/architecture.md](docs/architecture.md) | How the system fits together, where code lives, the Firestore data model |
| [docs/order-lifecycle.md](docs/order-lifecycle.md) | Every order status, who changes it, who gets notified |
| [docs/app-review.md](docs/app-review.md) | Known bugs and UI problems, in priority order |
| [docs/automation-plan.md](docs/automation-plan.md) | The plan for moving from WhatsApp operations to an automated system |
| [AGENTS.md](AGENTS.md) | Rules for AI coding assistants (and a quick start for new developers) |
| [plan.md](plan.md) | The original plan from December 2025. **Out of date**: it describes S3, chat, writer matching and a web admin that were never built |

## Run it locally

You need Flutter 3.35.6 and access to a Firebase project.

```bash
cp .env.example .env
```

Fill in `.env` with **test** values, then:

```bash
flutter pub get
```

```bash
flutter run
```

`.env` is packaged inside the app, so anyone can extract it. Put only publishable values in it, never a secret.

`lib/firebase_options.dart` points at the live Firebase project. There is no separate development project yet, so orders you create locally are real orders in the live database.

### Notification service

Push notifications are sent by a separate Node process. See [notification-service/README.md](notification-service/README.md).

```bash
cd notification-service && npm install && npm start
```

`functions/index.js` is an older Cloud Function doing the same job. Do not deploy both, or every push is sent twice.

## Check your changes

```bash
flutter analyze
```

```bash
flutter test test/notification_test.dart
```

State measured in December 2026: `flutter analyze` reports 121 issues (2 errors, both in the unused script `simulate_request.dart`). Of the three test files, only `notification_test.dart` passes. `widget_test.dart` is the Flutter counter template, and `simulation_test.dart` needs a live Firebase connection and would create a real order, so do not run it on a device.

## Release

A full Play Store release. Increase `version` in `pubspec.yaml` first:

```bash
shorebird release android --flutter-version=3.35.6
```

A small Dart-only change to a version that is already released (replace the version number):

```bash
shorebird patch --platforms=android --release-version=1.0.0+4
```

The Gradle file in this repo signs release builds with the debug key, which the Play Store does not accept. The real signing setup is not in the repo and still needs documenting.
