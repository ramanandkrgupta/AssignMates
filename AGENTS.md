# AGENTS.md

Guide for AI coding assistants and new developers. `CLAUDE.md` imports this file, so edit only this one.

## What this is

A Flutter app (student, writer and admin roles in one binary) on Firebase, with a small Node service for push. A marketplace for handwritten assignments, practical files and Ed Sheets in Indore and Bhopal. Real users and real money: treat the live Firebase project as production.

Read `docs/architecture.md` before changing structure and `docs/order-lifecycle.md` before touching anything that writes `requests.status`.

## Commands

```bash
flutter pub get
flutter analyze            # baseline: 121 issues, 2 errors in simulate_request.dart; do not add more
flutter test test/notification_test.dart
node --check notification-service/index.js
```

Use Flutter 3.35.6.

## Do not

- Do not run `simulate_request.dart`, `list_users.dart` or `test/simulation_test.dart` against live Firebase. They read real users, and two of them create real orders.
- Do not put secrets in `.env`. It is a Flutter asset and ships inside every build.
- Do not commit `.env`, service-account JSON or signing keys.
- Do not deploy `functions/` and `notification-service/` together. Both send push for the same documents.
- Do not trust `plan.md`. It is the original plan, not the current design.

## Where things are

| Task | File |
|---|---|
| All Firestore reads and writes | `lib/src/services/firestore_service.dart` |
| Order model | `lib/src/models/request_model.dart` |
| Create order, price estimate | `lib/src/screens/student/create_request_screen.dart` |
| Student order tracking, payment, cancel | `lib/src/screens/student/request_history_screen.dart` |
| Admin order board | `lib/src/screens/admin/admin_orders_screen.dart` |
| Assign a writer, set final price | `lib/src/screens/admin/assign_writer_screen.dart` |
| Writer work queue, proof upload | `lib/src/screens/writer/writer_orders_screen.dart` |
| Change a user's role | `lib/src/screens/admin/admin_users_screen.dart` |
| Push delivery | `notification-service/index.js` |
| Role routing at startup | `lib/src/screens/auth/splash_screen.dart` |

Not reachable from the app today: `AdminRequestDetailsScreen`, `WriterRequestDetailsScreen`, `MessagesScreen`, and `_showAdminManageDialog` in the admin order board.

## Conventions

- State: Riverpod 2. Services are exposed as providers. The exception is `cloudinaryServiceProvider`, which is a plain object despite its name.
- Change an order's status only with `updateRequestStatusWithStep`, so the change also lands in `timeline`. Set `notificationsSent: {'<role>': false}` for each role to notify; the Node service sends it and flips the flag to `true`.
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
