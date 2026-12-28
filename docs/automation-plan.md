# Automation plan

**Draft.** The goal: an order goes from request to delivery without an admin, and staff handle only exceptions.

Values marked † are starting guesses. Put them in settings and tune them with real data.

## Where the manual work goes

| Today | Automated |
|---|---|
| Admin checks pages and price | Price calculated on the server; an admin reviews only unusual orders |
| Forward details to WhatsApp groups | Offers sent to matching writers in the app |
| Wait for someone to say yes | Writer taps Accept; the first one gets it |
| Admin picks someone nearby | Match score based on college and distance |
| Admin updates both sides | Every status change notifies the right people |
| Chase payment | Automatic reminders, then automatic release |
| Arrange delivery by phone | Delivery choice at order time, OTP at handover |
| Work out what each writer is owed | Earnings recorded for every order |
| Admin makes someone a writer | Writer applies in the app; admin only approves |

## Target order lifecycle

```mermaid
stateDiagram-v2
  [*] --> submitted
  submitted --> needs_review: unusual order
  submitted --> matching: price confirmed by student
  needs_review --> matching: admin confirms
  matching --> awaiting_payment: writer accepts
  matching --> needs_admin: nobody accepts
  needs_admin --> awaiting_payment: admin assigns
  awaiting_payment --> matching: writer hold expires
  awaiting_payment --> in_progress: payment confirmed by server
  in_progress --> proof_submitted
  proof_submitted --> in_progress: student asks for correction
  proof_submitted --> balance_due: accepted, half paid
  proof_submitted --> ready: accepted, fully paid
  balance_due --> ready: balance paid
  ready --> out_for_delivery
  out_for_delivery --> delivered: OTP entered
  delivered --> closed: writer earnings released
```

Any order can also move to `cancelled`, or to `disputed` until an admin decides.

Three rules hold it together:

1. **Only the server changes status, price and payment.** The app asks; the server checks who is asking and whether the move is allowed.
2. **Work starts only after payment is confirmed.**
3. **Every wait has a time limit,** and something defined happens when it runs out.

## The parts

### 1. Writer onboarding

Keep Google sign-in. Add a "Become a writer" button on the login and profile screens.

| Step | Collects | Why |
|---|---|---|
| 1. Basics | Name, phone with OTP | A reachable, real number |
| 2. College and area | College from a list, year, hostel or area | Matching |
| 3. Skills | A4, Ed Sheet, diagrams, practical files, languages | Offer only suitable work |
| 4. Samples | 3 photos of handwriting, 1 drawing if offered | Quality check |
| 5. Capacity | Pages per day, days off | Avoid overload |
| 6. Payment and ID | UPI ID, college ID photo | Payment and accountability |
| 7. Rules | Accept deadlines, quality and cancellation terms | Clear expectations |

Status moves through `applied` → `trial` → `active`, or `rejected` with a reason. An admin approves or rejects from one screen. The first 2 orders† are small trial orders. Repeated lateness moves a writer to `paused`.

Store the college ID photo privately, limit it to admins, and delete it once checked.

### 2. Matching

**First version built.** [matching.md](matching.md) describes what runs today. The rest of this section is the target: distance, ratings and pages per day are not used yet.

A writer is considered only if active, available, skilled for the page type, and able to finish on time: pages in hand plus this order must fit pages per day × days left.

| Factor | Points† |
|---|---|
| Same college | 40 |
| Distance (under 2 km full, over 10 km none) | 20 |
| On-time rate | 15 |
| Rating | 15 |
| Light current load | 10 |

New writers start with average scores so they still get work.

Offers go out in waves†: top 5 for 10 minutes, next 10 for 15 minutes, then every suitable writer in the city for 20 minutes, then an admin. Urgent orders use shorter waves. The writer sees pages, deadline, area and their pay, but not the student's phone or full address. Accepting runs in a transaction, so two writers cannot both win.

This needs a **college list** with location, instead of free text. Start with the colleges your current users typed, cleaned by hand.

### 3. Price and payment

- The server calculates the price and saves the full breakdown on the order: pages, rate, urgency, delivery, total. That quote does not change unless the order does.
- The server creates each Razorpay order and confirms payment by webhook. Razorpay's guide says [payments made without an order ID cannot be captured and are refunded automatically](https://razorpay.com/docs/payments/payment-gateway/flutter-integration/standard/integration-steps).
- A writer who accepts is held for 2 hours† while the student pays. Reminders go out at 15 and 60 minutes.
- Refund rules are shown before payment. Suggested†: full refund before work starts, partial after it starts, admin decision after proof.
- **Writer earnings** are ledger entries: earned, delivery fee, penalty, paid. Begin with one weekly UPI payment run from that list. Automate payouts only once the ledger has matched reality for a month.

### 4. Delivery

The student picks a method with a price before paying:

| Method | Charge | Proof of delivery |
|---|---|---|
| Pickup at college | Free | OTP |
| Writer delivers | Writer's own fee, up to a limit you set | OTP |
| Parcel service (Rapido and similar) | Estimate by distance, paid by student | Tracking link and OTP |
| Courier | Fixed by city or weight | Tracking number |

Book parcels by hand at first and paste the link into the order. Look into a booking API only when volume justifies it. Copy the address onto the order, so later profile edits do not change it.

### 5. Notifications and WhatsApp

Your customers already use WhatsApp, so keep it as a channel, not as the system of record.

1. **Now:** a standard message for groups with a link that opens the order in the app.
2. **Next:** send key updates to customers through the official WhatsApp Business Platform: order confirmed, payment link, proof ready, out for delivery.
3. **Later:** let a WhatsApp chat create a draft order.

One reseller lists about [₹0.145 per utility message in India](https://m.aisensy.com/blog/whatsapp-pricing-update-october-2026/), so 5 messages an order would cost under ₹1. Confirm on [Meta's pricing page](https://developers.facebook.com/docs/whatsapp/pricing). Avoid unofficial WhatsApp bots, which can get your number banned.

All messages come from one place on the server, keyed by order, event and person, so nothing is sent twice.

### 6. Traceability and accountability

Each order gets a permanent list of events at `requests/{id}/events`. Only the server writes there, and nothing is edited or deleted.

| Field | Example |
|---|---|
| `type` | `status_changed`, `offer_sent`, `price_changed`, `refund_issued` |
| `from`, `to` | `matching`, `awaiting_payment` |
| `actorId`, `actorRole` | Who did it, or `system` |
| `reason` | Required for cancel, refund, reassign and price change |
| `at` | Server time, not phone time |

This answers any dispute: who, what, when, why. Changes of role, price list and writer status get the same treatment in `audit_logs`.

Ratings come from delivered orders only. Each writer's on-time rate, correction rate and drop-out rate are calculated from events, not typed in.

### 7. Admin becomes exception handling

The first screen is a short list of problems, each with a button to fix it:

- Nobody accepted
- Deadline close and no proof
- Proof waiting over 12 hours†
- Payment received but order not updated
- Correction asked twice, or dispute opened
- New writer application

## Server

Use Firebase Cloud Functions: you already use Firebase, and it removes the separate server that has to stay awake. It needs the pay-as-you-go plan, so set a budget alert first.

| Function | Trigger |
|---|---|
| `createOrder`, `acceptOffer`, `submitProof`, `reviewProof`, `confirmDelivery`, `cancelOrder` | Called by the app |
| `razorpayWebhook` | Razorpay |
| `runMatching`, `sendNotification` | Database change |
| `checkTimeouts` | Every 5 minutes |
| `dailyReport` | Each morning |

New collections: `colleges`, `writer_profiles`, `offers`, `ledger`, `audit_logs`, and `events` under each order.

## Phases

Each phase is useful alone. Do not start one before the previous one is stable.

| Phase | Contents | Done when |
|---|---|---|
| **0. Make it safe** | Private security list, development Firebase project, rules in the repo, bugs B1–B10 | No order can get stuck, and payments match Razorpay every day |
| **1. Server in charge** | Cloud Functions for status, price and payment; event history; CI and tests | The app no longer writes status or payment |
| **2. Writer side** | Writer application, college list, writer home, earnings, accept or decline | New writers join without an admin changing roles |
| **3. Auto-matching** | Scores, offer waves, time limits, "needs action" screen | Most orders are assigned without an admin |
| **4. Delivery and money** | Delivery choice, OTP, refunds, weekly payout list | No delivery or payout is arranged by phone |
| **5. Grow** | WhatsApp updates, ratings, reports, new cities | A new city needs only settings, not code |

Run matching in **suggest mode** first: it ranks writers and an admin confirms. Turn on automatic offers when the admin accepts the top suggestions almost every time.

## What to measure

| Number | Tells you |
|---|---|
| Orders completed without admin action | How automated you really are |
| Time from order to writer accepted | Whether you have enough writers |
| Orders cancelled before payment, by reason | Whether price or speed loses customers |
| Delivered on time | Reliability |
| Proofs accepted first time | Quality |
| Margin per order after delivery and refunds | Whether growth makes money |

Record these for current WhatsApp orders too, for two weeks. Without a "before" number you cannot show improvement.

## Decisions needed from the owner

1. How is the student's payment split between writer and platform?
2. Does the student pay before or after a writer accepts? This plan assumes **after**, which avoids refunds when nobody is free.
3. What are the refund rules once work has started?
4. What is the highest fee a writer may charge for self-delivery?
5. Who approves writers, and how fast?
