# Order lifecycle

How an order moves today, taken from the code. The planned lifecycle is in [automation-plan.md](automation-plan.md#target-order-lifecycle).

## Flow

```mermaid
stateDiagram-v2
  [*] --> created: student submits
  created --> verified: admin confirms page count
  verified --> assigned: admin picks writer and price
  created --> assigned: admin can skip verification
  assigned --> in_progress: student pays 50% or 100%
  in_progress --> review_pending: writer uploads proof
  review_pending --> payment_remaining_pending: student accepts, 50% was paid
  review_pending --> delivering: student accepts, 100% was paid
  payment_remaining_pending --> delivering: student pays the rest
  delivering --> completed: admin marks delivered
```

Students can cancel in `created`, `verified`, `assigned` and `payment_pending`. An admin can cancel any open order.

`payment_pending` is handled throughout the code, but nothing sets it. An `assigned` order is the one waiting for payment.

## Who does what

| New status | Done by | Screen | Notified |
|---|---|---|---|
| `created` | Student | Create request | Student and admin (twice each, see B6) |
| `verified` | Admin | Order board | Student |
| `assigned` | Admin | Assign writer | Student, writer |
| `in_progress` | Student payment, or writer's Start Work | Orders | Payment: student, admin. Start Work: student |
| `review_pending` | Writer | Writer orders | Student, admin |
| `payment_remaining_pending` | Student | Verify & Accept | **Nobody, and no timeline entry** |
| `delivering` | Student | Verify & Accept, or final payment | Accept: **nobody, no timeline entry**. Payment: student, admin |
| `completed` | Admin | Order board | Student |
| `cancelled` | Student or admin | Orders | By student: admin. By admin: student. **Never the writer** |

## What still happens outside the app

- Taking orders that arrive on WhatsApp and typing or forwarding the details
- Posting to writer groups and finding someone who accepts
- Choosing a writer from the same college or nearby
- Agreeing the writer's payment and paying them
- Booking a courier, or arranging self-delivery and its charge
- Telling the writer the deadline and delivery address (the writer screen shows neither)
- Corrections after proof, replacing a writer who drops out, and refunds
