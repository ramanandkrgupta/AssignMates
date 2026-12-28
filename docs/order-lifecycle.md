# Order lifecycle

How an order moves today. The rules are in `lib/src/models/order_rules.dart`, and `firestore.rules` enforces the same moves. The planned lifecycle is in [automation-plan.md](automation-plan.md#target-order-lifecycle).

## Flow

```mermaid
stateDiagram-v2
  [*] --> created: student submits
  created --> verified: admin confirms page count
  verified --> assigned: a writer accepts an offer, or admin picks one
  created --> assigned: admin can skip verification
  assigned --> in_progress: student pays 50% or 100%
  in_progress --> review_pending: writer uploads proof
  review_pending --> in_progress: student asks for a correction
  review_pending --> payment_remaining_pending: student accepts, 50% was paid
  review_pending --> delivering: student accepts, 100% was paid
  payment_remaining_pending --> delivering: student pays the rest
  delivering --> completed: admin marks delivered
```

Students can cancel until they pay. An admin can cancel any open order; if money was paid, Order History shows a refund due.

While offers are out, the order stays `verified` and `matching.state` is `searching`. See [matching.md](matching.md).

An admin can replace the writer until proof is submitted. The price is fixed after the first payment.

The estimate the student sees is saved on the order (`quotedPrice`). It becomes the suggested price and does not rise when we are slow. It changes only if an admin corrects the page count. The admin can still type another price, and sees the student's estimate next to it.

`payment_pending` is handled throughout the code, but nothing sets it. An `assigned` order is the one waiting for payment.

## Who does what

| New status | Done by | Screen | Notified |
|---|---|---|---|
| `created` | Student | Create request | Student, admin |
| `verified` | Admin | Order board | Student |
| `assigned` | Writer accepts an offer, or an admin | Offers, or Assign writer | Student, writer (and admin, for an offer) |
| `in_progress` | Student payment, or an admin recording one | Orders | Student, admin, writer |
| `review_pending` | Writer | Writer orders | Student, admin |
| `in_progress` again | Student | Ask for a correction | Admin, writer |
| `payment_remaining_pending` | Student | Verify & Accept | Admin, writer |
| `delivering` | Student | Verify & Accept, or final payment | Accept: admin, writer. Payment: student, admin |
| `completed` | Admin, when nothing is unpaid | Order board | Student, writer |
| `cancelled` | Student or admin | Orders | By student: admin, writer. By admin: student, writer |

There is no Start Work button: payment starts the work.

## What still happens outside the app

- Taking orders that arrive on WhatsApp and typing or forwarding the details
- Paying the writer (the agreed amount is saved on the order)
- Booking a courier, or arranging self-delivery and its charge
- Giving the writer the exact delivery address, when the writer delivers
- Sending refunds, in the Razorpay dashboard
