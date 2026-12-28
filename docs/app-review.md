# App review

Open findings from reading all of the app's Dart code and both notification services, December 2026. Line numbers are from before the MVC change. The analyzer and tests were run; the app itself was not run on a phone, so items marked *check on device* need a quick manual test.

Security and payment-protection findings are kept outside this repo.

## What already works well

- One app covers the whole order, from request to proof to delivery, with sensible statuses.
- Google sign-in is quick, and orders accept PDF, image, video and voice instructions.
- City-based pricing can be edited by an admin without an app release.
- The proof-photo step before final payment is a good trust feature. Keep it.
- `timeline` is a good base for a full history.

## Bugs

B1 to B10, B17 and B21 are fixed.

### Still open

| ID | Problem | Where |
|---|---|---|
| B11 | **The quoted price is not saved, and can rise.** The student sees an estimate, but the order stores 0. The suggested price is worked out again when a writer is assigned, using the days left *then*, so our delay adds an urgency charge. Save the quote with the order. | `create_request_screen.dart:440`, `assign_writer_screen.dart:128` |
| B12 | **City spelling changes the price.** "indore" does not match "Indore" and falls back to the default. Use a fixed city list. | `firestore_service.dart:207` |
| B13 | **After a fresh install, writers and admins can land on the student home** until they restart. First login goes to `HomeScreen` without checking the role. In the same session, signing out leaves a screen that loads forever. | `login_screen.dart:55`, `onboarding_screen.dart` |
| B14 | **Foreground alerts can multiply.** Each in-app banner calls `init()` again, which adds another message listener. | `notification_handler.dart:73`, `notification_service.dart:38` |
| B15 | **Signing out keeps the push token.** On a shared phone, the next person gets the previous user's order alerts. Refreshed tokens are also not saved. | `auth_service.dart:43` |
| B16 | **The admin unread badge does not clear.** "Mark all read" skips notifications addressed to `admin`. Admins also get no in-app banner for new orders. | `firestore_service.dart:179`, `notification_handler.dart:52` |
| B18 | **Tapping a notification does not open the order.** | `notification_screen.dart`, `notification_handler.dart` |
| B19 | **Call and WhatsApp buttons may do nothing on Android 11+.** The manifest lacks the `tel` and `https` entries that `canLaunchUrl` needs. *Check on device.* | `AndroidManifest.xml` |
| B20 | **Writers always see 0 active and 0 completed** on their profile, because it counts orders they placed as a student. | `stats_provider.dart` |
| B22 | **Web payment may not start.** In a web preview, the Razorpay plugin did not answer (`MissingPluginException`). *Check in a real browser.* | `web_payment_helper_web.dart` |

## User interface

### Student

| Problem | Suggestion |
|---|---|
| Create Request is one long page with 8 sections. Phone and location come last, and a missing one shows only a small message. | Four short steps: files, details, address, review and price. Keep the price visible at the bottom. |
| The home hero says "Secure. Anonymous. Private." but staff see name, phone, college and address. | Replace with something true and useful: price per page, delivery time, active order. |
| "You will get a call in 10 minutes" is promised at any hour. | Say what happens next, with a time you can keep. |
| Tracking shows 9 steps, mostly internal. | Five: Placed, Confirmed and paid, Writing, Check proof, Delivered. |
| Delivery time is free text, and there is no tracking link or delivery confirmation. | See Delivery in the [automation plan](automation-plan.md#4-delivery). |
| First launch asks for location and notifications before the app has explained itself. | Ask when needed: location at the address step, notifications after the first order. |
| "My college isn't listed" and the Settings icon do nothing. The camera switch changes nothing. | Build or remove them. |

### Writer

| Problem | Suggestion |
|---|---|
| Home is a welcome message and a black button that does nothing. | Show today's work: due soonest first, new offers, this week's earnings. |
| No completed orders, earnings or payment history. | Add an Earnings tab. |
| No way to refuse an order. | Accept or decline, with a time limit. |

### Admin

| Problem | Suggestion |
|---|---|
| Each order is a full-size card, and every order ever placed is loaded each time. | A compact list with search and filters, loading 25 at a time. |
| The tabs "Ongoing", "Paid" and "Final" do not say what needs attention. | A "Needs action" list: unassigned, unpaid, late, proof waiting. |
| The Users list has no search, and one tap makes someone an admin with no confirmation or record. | Search, a confirmation dialog, and an audit entry. |

### All screens

- The brand colour is hard-coded about 150 times, while the theme still uses template violet. Move colours, text and buttons into one theme.
- White, black and dark-grey screens are mixed even within one role. Pick one look per role, or support light and dark properly.
- There are no accessibility labels, and much text is 10 px. Use 12 px or larger.
- Raw errors such as `Error: PlatformException…` are shown to users.

## Code health

| Finding | Suggestion |
|---|---|
| Statuses are plain strings in over 10 files. The admin and student screens number the steps differently. | One `OrderStatus` enum with its label, colour and step. |
| No development Firebase project. | Create one before the next feature. |
| No crash reporting or analytics. | Add Crashlytics and a few events. |
| `widget_test.dart` is the Flutter template and fails; `simulation_test.dart` needs live Firebase. | Delete both. |
| Older screens (sign-in, profile, pricing, support, users) still call services directly. | Move each to a controller when you next change it. |
| No CI. | Run analyze and tests on every pull request. |
| `npm audit` reports 28 issues in `notification-service` (4 critical, 16 high). | Start by upgrading `firebase-admin`. |
| Leftover files: icon scripts, `analyze_output.txt`, `Plan.mdc`, empty `play-store.txt`, two one-off Dart scripts. | Delete after a quick look. |
| The Play Store listing says writers can browse and pick requests. This code has no such screen. | Update the listing, or build it. |
| The Play Store shows an update on 16 January 2026, but this repo's last code change is 29 December 2025. | Confirm that the released code is in the repo. |
