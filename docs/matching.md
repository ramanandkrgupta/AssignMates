# Finding a writer

An admin checks a new order, sets the price and the writer's pay, and presses **Save**. The notification service then offers the order to the best writers. The first one to accept gets it.

## What happens

```mermaid
flowchart TD
  A[Admin verifies and sets price and pay] --> B[Service ranks writers]
  B --> C[Offers go out with a time limit]
  C -->|someone accepts| D[Order assigned, student asked to pay]
  C -->|time is up, or everyone declines| E{Another round?}
  E -->|yes| B
  E -->|no| F[Admin is told: raise the pay or choose a writer]
```

| Round | Writers asked | Time to answer |
|---|---|---|
| 1 | Best 5 | 10 minutes |
| 2 | Next 10 | 15 minutes |
| 3 | Everyone left | 20 minutes |

With less than 24 hours to the deadline, each round takes a third of the time.

The offer shows pages, deadline, college and city, pay, and the start of the instructions. It never shows the student's name, phone, address or price.

## Who is asked

A writer must be switched to Available, have fewer than 3 open orders, and share the student's college or city. If the student's city is not known, all available writers can be asked. Spelling does not matter: see [Colleges](onboarding.md#colleges).

If the writer's application says so, they only get the page types they do, and only orders they can finish in time at their pages per day.

## Score

| Factor | Points | Measured by |
|---|---|---|
| Nearness | 35 | Same college: full. Same city: 40% |
| Handwriting | 20 | The admin's review |
| On time | 20 | Finished orders delivered before the deadline |
| Acceptance | 15 | Past offers accepted |
| Free capacity | 10 | Open orders, out of 3 |

New writers start at 80% on time and 50% acceptance, and their own results take over as they work. The points are in `notification-service/lib/scoring.js`.

## The learning model

Every offer stores what was known when it was sent and how the writer answered. From this, a small model (logistic regression, no outside service) learns how likely a writer is to accept an order, using the pay per page, the days left and the factors above.

It retrains when the service starts and once a day. It stays **off** until all of these are true:

- At least 300 answers
- At least 50 accepted and 50 not accepted
- On the newest 20% of answers, which it has not seen, it predicts at least 5% better than a plain average

When it is on, it replaces only the 15 acceptance points. It never decides alone who gets an order. `match_models/current` shows whether it is on, and why.

## Situations handled

| Situation | Result |
|---|---|
| Two writers accept together | One gets the order; the other is told |
| Order is cancelled, or an admin assigns by hand | Open offers are withdrawn |
| A writer accepts several offers at once | Refused at 3 open orders |
| The service restarts | The search continues; progress is in Firestore |
| The service is down | The admin's To do tab shows a red warning after about 12 minutes |
| Nobody accepts | The order moves to the top of the To do tab |

## Still manual

- Checking a new order and its files, because they can contain contact details
- Setting the price and the writer's pay
- Replacing a writer who accepted and then stops answering
- Students who do not pay: the writer's place stays taken until someone cancels. The To do tab shows it after 12 hours

## Files

| Part | File |
|---|---|
| Rounds and answers | `notification-service/lib/matching.js` |
| Score | `notification-service/lib/scoring.js` |
| Learning model | `notification-service/lib/match_model.js` |
| Start a search | `AdminOrderController.findWriter` |
| Writer's offer cards | `lib/src/widgets/offer_list.dart` |
| Admin's To do tab | `lib/src/models/order_alerts.dart`, `lib/src/screens/admin/needs_action_list.dart` |
