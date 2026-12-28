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

There is no application server. The app writes to Firestore directly, and the only backend code sends notifications. Firestore rules and indexes are not in the repo, so they can only be seen in the Firebase console.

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

Every new account is a student. An admin makes someone a writer or admin from the Users tab.

## Folders

```
lib/src/
  models/      Firestore document classes
  providers/   auth, unread count, student order stats
  services/    auth, Firestore, Cloudinary, notifications
  screens/     auth, home, student, writer, admin, common
  widgets/     shared widgets
  utils/       Razorpay web / mobile switch
notification-service/   Node process that sends push (in use)
functions/              older Cloud Function for push (no package.json)
```

`firestore_service.dart` is the only data layer. Screens call it directly, and most business logic (pricing, status changes, payment handling) lives inside the screen widgets.

## Data model

### `users/{uid}`

| Field | Notes |
|---|---|
| `role` | `student`, `writer` or `admin` |
| `displayName`, `email`, `photoURL` | From Google |
| `collegeId` | Free text typed by the user, not an ID |
| `city` | Free text, or detected from GPS |
| `location` | Address as text. Latitude and longitude are saved only if no address was found |
| `phoneNumber` | Not verified |
| `fcmToken` | One device per user |
| `isAvailable` | Writer's on/off switch |
| `sampleWorkUrls` | Up to 4 writer samples |
| `isWriterApproved`, `rating` | Stored, never used |

### `requests/{id}`

| Field | Notes |
|---|---|
| `studentId`, `assignedWriterId` | User IDs |
| `instructions`, `attachmentUrls`, `voiceNoteUrl` | The work to do. `mediaUrls` is always empty |
| `pageType`, `pageCount`, `deadline` | `A4` or `EdSheet` |
| `budget` | Final price. 0 until an admin assigns a writer |
| `finalAmount` | Copy of `budget` |
| `status` | See [order-lifecycle.md](order-lifecycle.md) |
| `timeline[]` | Status, title, description, time, and which roles were notified |
| `payments[]`, `paidAmount`, `paymentStatus`, `isHalfPayment` | Payment record |
| `verificationPhotos[]` | Proof of finished work |
| `estimatedDeliveryTime` | Free text such as "Today 5 pm" |
| `cancelledBy`, `cancellationReason` | `user` or `admin` |
| `isPageCountVerified` | Set when an admin verifies |
| `urgency`, `isLocationVerified` | Stored, never used |

### Other collections

| Collection | Purpose |
|---|---|
| `notifications` | One document per notification. `targetUserId` is a user ID, or `admin` for all admins. `status` goes from `pending` to `sent` |
| `pricing` | One document per city plus `default`: A4 page price, Ed Sheet price, urgency surcharges |
| `enquiries` | Support messages, and a record of each tap on WhatsApp or Call |
| `settings/community_links` | Links shown on the support screen |

## Pricing

- **A4:** (page price + urgency surcharge) × pages. The surcharge applies at 3, 2 and 1 days left.
- **Ed Sheet:** sheet price × sheets, no surcharge.
- The city must match exactly, including capital letters. Otherwise the `default` price is used.

The calculation exists twice, in `create_request_screen.dart` and `assign_writer_screen.dart`. Change both together.

## Notifications

1. The app adds a timeline step with `notificationsSent: {'student': false}`.
2. `notification-service` watches `requests`, creates a `notifications` document and sets the flag to `true`.
3. The same service watches `notifications`, sends the push and marks the document `sent`.
4. While the app is open, `NotificationHandler` also shows a banner from the `notifications` stream.

If the Node process is not running, no push is sent. The setup guide suggests Render's free plan, which [stops a service after 15 minutes without inbound traffic](https://render.com/docs/free). Firestore listeners do not count as inbound traffic, so pushes can be delayed until something wakes it.
