# Architecture

Describes the code as of December 2026. For the planned design see [automation-plan.md](automation-plan.md).

## Overview

```mermaid
flowchart LR
  App["Flutter app<br/>student / writer / admin"]
  Auth["Firebase Auth<br/>Google sign-in"]
  DB[("Firestore")]
  CDN["Cloudinary<br/>files and photos"]
  Pay["Razorpay checkout"]
  Node["notification-service<br/>Node"]
  FCM["Firebase Cloud Messaging"]

  App --> Auth
  App <--> DB
  App --> CDN
  App --> Pay
  DB --> Node
  Node --> DB
  Node --> FCM --> App
```

There is no application server. The app writes to Firestore directly, within the limits of `firestore.rules`. The Node service sends notifications, checks chat messages and builds public writer profiles. Indexes are not in the repo; they are in the Firebase console.

## App start and roles

`main.dart` loads `.env`, starts Firebase and opens `NotificationHandler(child: SplashScreen())`. `SplashScreen` watches the user document:

| Condition | Screen |
|---|---|
| Not signed in, first launch | `OnboardingScreen`, then `LoginScreen` |
| Not signed in | `LoginScreen` |
| `role == 'admin'` | `AdminDashboardScreen` |
| `role == 'writer'` | `WriterDashboardScreen` |
| No college saved | `ProfileSetupScreen` |
| Otherwise | `HomeScreen` (student) |

`SplashScreen` stays at the bottom of the app and is the only place that chooses a home.

Every new account is a student. Writers come from approved applications; see [onboarding.md](onboarding.md). An admin makes someone an admin from the Users tab.

## Folders

```
lib/src/
  models/        Model: data classes and rules (order_rules, pricing, handwriting)
  controllers/   Controller: every action that changes an order, a sample or a chat
  screens/       View: auth, home, student, writer, admin, common
  widgets/       View: shared widgets
  services/      Data access: auth, Firestore, Cloudinary, notifications
  providers/     Riverpod: auth, unread count, order stats, open tab, applications and colleges
  utils/         contact filter, place names, phone numbers, attachments, errors, Razorpay web / mobile switch
notification-service/   Node process: push, chat checks, writer profiles (in use)
functions/              older Cloud Function for push (no package.json)
```

## Layers (MVC)

```mermaid
flowchart LR
  View["View<br/>screens, widgets"] -->|user action| Controller["Controller<br/>controllers"]
  Controller --> Model["Model<br/>models"]
  Controller --> Data["Data access<br/>services"]
  Data -->|live updates| View
```

| Layer | Does | Must not |
|---|---|---|
| Model | Holds data and answers questions such as `order.canWriterSubmitProof` | Import services, controllers or screens |
| Controller | Checks the rule on the latest order, saves the change, notifies people | Import screens, widgets or Material |
| View | Shows data, collects input, calls a controller through `runAction` | Change an order directly |
| Service | Talks to Firestore, Cloudinary and Firebase | Contain business rules |

`test/architecture_test.dart` fails if a file breaks these limits. Controllers throw `AppException` with a message that is safe to show; any other error becomes a general message.

To add an order action: add the rule to `models/order_rules.dart` and `firestore.rules`, add a method to a controller, test it with `test/support/fakes.dart`, then call it from the screen.

Sign-in, pricing and support screens are older and still call services directly. Move each to a controller when you next change it.

## Data model

### `users/{uid}`

| Field | Notes |
|---|---|
| `role` | `student`, `writer` or `admin` |
| `displayName`, `email`, `photoURL` | From Google |
| `collegeId` | The college **name**, despite the field's name |
| `collegeKey` | ID in `colleges`. Missing on accounts from before the college list |
| `city` | From a short list, or typed |
| `location` | Address as text |
| `phoneNumber` | Not verified |
| `fcmToken` | One device per user. Removed on sign-out |
| `isAvailable` | Writer's on/off switch |
| `sampleWorkUrls` | Up to 4 writer samples |
| `approvedSampleUrls`, `handwriting` | Admin's review of a writer. Only admins can write these |
| `isWriterApproved` | Verified through an application. Only admins can write it |
| `pageTypes`, `pagesPerDay` | What the writer can do, copied from the application |
| `rating` | Stored, never used |

### `requests/{id}`

| Field | Notes |
|---|---|
| `studentId`, `assignedWriterId` | User IDs |
| `instructions`, `attachmentUrls`, `voiceNoteUrl` | The work to do. `mediaUrls` is always empty |
| `pageType`, `pageCount`, `deadline` | `A4` or `EdSheet` |
| `budget` | Final price. 0 until an admin assigns a writer |
| `finalAmount` | Copy of `budget` |
| `quotedPrice`, `quotedPages` | The estimate the student saw when ordering |
| `status` | See [order-lifecycle.md](order-lifecycle.md) |
| `timeline[]` | Status, title, description, time, which roles were notified, and optional wording per role (`roleMessages`) |
| `payments[]`, `paidAmount`, `isHalfPayment` | Payment record. Never put personal details here |
| `paymentStatus` | `unpaid`, `half_paid`, `fully_paid` or `refunded`. Older orders have `paid` |
| `verificationPhotos[]` | Proof of finished work |
| `writerPayout` | What the writer earns, in rupees |
| `matching` | Search for a writer: `state` (`searching`, `found`, `needs_admin`, `stopped`), `round`, `asked`, `nextRoundAt`. See [matching.md](matching.md) |
| `deliveryArea` | College and city, for the writer. Never the full address |
| `revisionNote`, `revisionCount` | Corrections the student asked for |
| `estimatedDeliveryTime` | Free text such as "Today 5 pm" |
| `cancelledBy`, `cancellationReason` | `user` or `admin` |
| `isPageCountVerified` | Set when an admin verifies |
| `urgency`, `isLocationVerified` | Stored, never used |

### Other collections

| Collection | Purpose |
|---|---|
| `requests/{id}/messages` | Delivered chat messages. Written only by the Node service |
| `chat_outbox` | Messages being checked, or blocked |
| `offers` | An order offered to one writer. Created and closed by the Node service; the writer sets only `response` |
| `match_models/current` | The learning model and whether it is in use |
| `contact_flags`, `chat_safety` | Blocked attempts, and a strike count per user. Admins only |
| `writer_applications/{uid}` | Personal details and verification of people who want to write. Only they and admins can read it |
| `colleges` | The shared college list: `new`, `verified` or `merged` |
| `writer_profiles` | What students may know about a writer. Written only by the Node service |
| `notifications` | One document per notification. `targetUserId` is a user ID, or `admin` for all admins. `status` goes from `pending` to `sent` |
| `pricing` | One document per city plus `default`: A4 page price, Ed Sheet price, urgency surcharges |
| `enquiries` | Support messages, and a record of each tap on WhatsApp or Call |
| `settings/community_links` | Links shown on the support screen |
| `settings/service_status` | `aliveAt`, updated by the Node service every 5 minutes |

## Pricing

- **A4:** (page price + urgency surcharge) × pages. The surcharge applies at 3, 2 and 1 days left.
- **Ed Sheet:** sheet price × sheets, no surcharge.
- The city matches in any spelling. A city without its own price uses `default`.

The calculation is `PricingModel.estimate`.

## Notifications

1. The app adds a timeline step with `notificationsSent: {'student': false}`.
2. `notification-service` watches `requests`, creates a `notifications` document and sets the flag to `true`.
3. The same service watches `notifications`, sends the push and marks the document `sent`.
4. While the app is open, `NotificationHandler` also shows a banner from the `notifications` stream.
5. Every tap goes through `openNotification`, which opens the chat, the order, the offers or the application. A push for someone who used the phone before is ignored.

If the Node process is not running, no push is sent. The setup guide suggests Render's free plan, which [stops a service after 15 minutes without inbound traffic](https://render.com/docs/free). Firestore listeners do not count as inbound traffic, so pushes can be delayed until something wakes it.
