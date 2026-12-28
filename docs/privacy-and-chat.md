# Privacy and chat

Students and writers never see each other's name, photo, phone, email or address. They talk through the order chat. This protects both sides, and keeps orders and payments inside AssignMates.

## Who sees what

| | Student | Writer | Admin |
|---|---|---|---|
| Student's name, phone, address | Own | No | Yes |
| Student's college and city | Own | Yes, as the delivery area | Yes |
| Writer's name, phone, college | No | Own | Yes |
| Writer code, handwriting grade, approved samples | Yes | Own samples | Yes |
| Writer's application: UPI ID, course, device, code photo | No | Own | Yes |
| Price the student pays | Yes | Not shown | Yes |
| Writer's pay | Not shown | Yes | Yes |
| Chat messages | Own order | Own order | All |
| Blocked messages | Own | Own | All |

`firestore.rules` enforces who can read `users`. Students read `writer_profiles` instead, which the notification service builds in `lib/profiles.js`. **Never add a personal field to that file.**

## How a chat message travels

```mermaid
sequenceDiagram
  participant A as Sender's app
  participant O as chat_outbox
  participant S as notification-service
  participant M as requests/{id}/messages
  A->>A: Check for contact details
  A->>O: Save as pending
  S->>O: Check again, on the server
  alt Clean
    S->>M: Deliver, then notify the other person
  else Contact details found
    S->>O: Mark as blocked
    S->>S: Add a strike; alert admins on every 3rd
  end
```

Only the server can write to `messages`. If the service is stopped, messages wait as "Checking…" and are delivered when it starts again.

## What the filter blocks

Phone numbers (with spaces, dots, words, Hindi digits, or split over several messages), emails, links, UPI IDs, social handles, and requests to talk or pay outside the app. Page lists, dates and prices are allowed.

The rules exist twice: `lib/src/utils/contact_filter.dart` gives a quick answer, and `notification-service/lib/contact_filter.js` decides. Both are tested with `test/fixtures/contact_cases.json`. To change a rule, add an example there first, then change both files.

A filter cannot catch everything. Text inside photos, PDFs, video and voice notes is not read, so an admin checks files before verifying an order, and checks samples before approving them. College names are checked too, because writers see them.

## Handwriting review

In the Writers tab, an admin opens a writer, approves samples and scores four things from 1 to 5: legibility (40%), consistency (25%), neatness (20%) and spacing (15%). The app turns the score into a grade from A to D. Assign Writer lists the same college first, then the same city, then the best handwriting.

## Situations handled

| Situation | What happens |
|---|---|
| Writer adds a sample showing a phone number | Students do not see it unless an admin approves it |
| Writer deletes an approved sample | It disappears for students too |
| Someone stops being a writer | Their public profile is deleted |
| Writer is replaced | The old writer loses the order and chat, and is told to stop |
| New writer joins an order | They can read the earlier chat, so work can continue |
| Student pays while the order is being cancelled | The payment is saved, and an admin is told to refund it |
| Admin cancels a paid order | Order History shows "Refund due" until it is marked as refunded |
| Order is cancelled while proof is uploading | The proof is not submitted |
| Student has not paid | The writer sees "do not start", and cannot submit proof |
| An order with a balance is ready to deliver | It cannot be completed; the student can still pay |
| Payment arrives in cash or by payment link | An admin records it on the order |
| A file fails to upload | The order or proof is not saved, and the user is told |
| Two people act on one order together | The second gets "This order has changed" |
| Order is completed or cancelled | The chat becomes read-only |
