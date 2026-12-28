# AGENTS.md

Guide for AI coding assistants and new developers. `CLAUDE.md` imports this file, so edit only this one.

## What this is

A Flutter app (student, writer and admin roles in one binary) on Firebase, with a small Node service for push. A marketplace for handwritten assignments, practical files and Ed Sheets in Indore and Bhopal. Real users and real money: treat the live Firebase project as production.

Read `docs/architecture.md` before changing structure and `docs/order-lifecycle.md` before touching anything that writes `requests.status`.

## Commands

```bash
flutter pub get
flutter analyze            # baseline: 92 issues, 2 errors in simulate_request.dart; do not add more
flutter test test/architecture_test.dart test/controllers test/models test/screens test/utils
cd notification-service && npm test && npm run test:emulator
```

Use Flutter 3.35.6.

## Do not

- Do not run `simulate_request.dart`, `list_users.dart` or `test/simulation_test.dart` against live Firebase. They read real users, and two of them create real orders.
- Do not put secrets in `.env`. It is a Flutter asset and ships inside every build.
- Do not commit `.env`, service-account JSON or signing keys.
- Do not deploy `functions/` and `notification-service/` together. Both send push for the same documents.
- Do not show a student and a writer each other's name, photo, phone, email or address, and do not add personal fields to `requests` or `writer_profiles`. See `docs/privacy-and-chat.md`.
- Do not assign a writer from the app when one accepts an offer. The app only sets `offers.response`; the Node service decides.
- Do not write to `requests/{id}/messages` from the app. Chat goes through `chat_outbox`.
- Do not make someone a writer except through `WriterApplicationController.approve`, and do not store photos of ID documents.
- Do not navigate to a role's home. `SplashScreen` chooses it from the user document.
- Do not trust `plan.md`. It is the original plan, not the current design.

## Where things are

| Task | File |
|---|---|
| What an order allows in each status | `lib/src/models/order_rules.dart` and `firestore.rules` |
| Order actions, by role | `lib/src/controllers/` |
| Chat | `lib/src/screens/common/order_chat_screen.dart`, `lib/src/controllers/chat_controller.dart`, `notification-service/lib/chat.js` |
| Writer matching and offers | `notification-service/lib/matching.js`, `scoring.js`, `match_model.js`; see `docs/matching.md` |
| Writer application, approval, suspension | `lib/src/controllers/writer_application_controller.dart`, `notification-service/lib/applications.js`; see `docs/onboarding.md` |
| College and city names | `lib/src/utils/place.dart` and `notification-service/lib/place.js` (keep them the same), `college_controller.dart` |
| What a tapped notification opens | `lib/src/screens/open_notification.dart` |
| Admin's To do list | `lib/src/models/order_alerts.dart` |
| Contact-detail filter | `lib/src/utils/contact_filter.dart` and `notification-service/lib/contact_filter.js` |
| Handwriting review | `lib/src/screens/admin/writer_review_screen.dart` |
| All Firestore reads and writes | `lib/src/services/firestore_service.dart` |
| Order model | `lib/src/models/request_model.dart` |
| Price estimate | `lib/src/models/pricing_model.dart` |
| Create order | `lib/src/screens/student/create_request_screen.dart` |
| Student order tracking, payment, cancel | `lib/src/screens/student/request_history_screen.dart` |
| Admin order board | `lib/src/screens/admin/admin_orders_screen.dart` |
| Assign a writer, set final price | `lib/src/screens/admin/assign_writer_screen.dart` |
| Writer work queue, proof upload | `lib/src/screens/writer/writer_orders_screen.dart` |
| Change a user's role | `lib/src/screens/admin/admin_users_screen.dart` |
| Push delivery | `notification-service/index.js` |
| Role routing at startup | `lib/src/screens/auth/splash_screen.dart` |

Not reachable from the app today: `AdminRequestDetailsScreen`, `WriterRequestDetailsScreen`, `MessagesScreen`.

## Conventions

- Architecture: MVC. Screens show data and call a controller through `runAction`; controllers hold the logic; models hold data and rules. `test/architecture_test.dart` checks this. See `docs/architecture.md`.
- State: Riverpod 2. Services are exposed as providers. The exception is `cloudinaryServiceProvider`, which is a plain object despite its name.
- Change an order only in a controller, with `moveOrder`. It saves the status and the `timeline` step together, and the Node service notifies the roles in `notify`.
- Do not also call `notifyUser` or `notifyAdmins` for the same event. That sends it twice.
- Dates in `users`, `requests` and `notifications` are epoch milliseconds. `enquiries.createdAt` is a Firestore `Timestamp`, and notifications written by the Node service are too.
- `requests.budget` is the final price in rupees that the student pays. `finalAmount` is a copy of it.
- Brand colour is `0xFFFFAF00`. It is hard-coded in about 150 places; new code should move toward the theme.

## Vocabulary

- **Order** and **request** are the same thing. The collection is `requests`; the UI says order.
- **Ed Sheet**: large engineering drawing sheet, priced per sheet.
- **Proof**: photos of finished work the writer uploads before delivery (`verificationPhotos`).
- **Half payment**: 50% before work, the rest after proof.

## When you finish a change

Update the doc that describes what you changed. If you fixed an item in `docs/app-review.md`, remove it from there.
