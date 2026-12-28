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
| [docs/matching.md](docs/matching.md) | How an order is offered to writers, the score, the learning model |
| [docs/onboarding.md](docs/onboarding.md) | Sign-up, writer applications and verification, the college list |
| [docs/privacy-and-chat.md](docs/privacy-and-chat.md) | Who can see what, the order chat, handwriting review, special situations |
| [docs/release.md](docs/release.md) | Testing on a phone, building the APK, releasing |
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

A separate Node process sends push notifications, checks chat messages and publishes writer profiles. **Without it, chat messages are not delivered.** See [notification-service/README.md](notification-service/README.md).

```bash
cd notification-service && npm install && npm start
```

`functions/index.js` is an older Cloud Function doing the same job. Do not deploy both, or every push is sent twice.

## Check your changes

```bash
flutter analyze
```

```bash
flutter test test/architecture_test.dart test/controllers test/models test/screens test/utils
```

The chat filter, and writer ranking:

```bash
cd notification-service && npm test
```

Writer matching, chat, profiles and database rules, on a local Firestore emulator (needs Java; never touches live data):

```bash
cd notification-service && npm run test:emulator
```

State measured in December 2026: `flutter analyze` reports 92 issues (2 errors, both in the unused script `simulate_request.dart`). `widget_test.dart` is the Flutter template and fails. `simulation_test.dart` needs a live Firebase connection and would create a real order, so do not run it.

## Release

Follow [docs/release.md](docs/release.md): test project, signing key, APK and Play Store builds, and the order to go live.
