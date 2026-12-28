# Sign-up, colleges and writer verification

## Sign-up

Everyone signs in with Google and starts as a student. Setup asks for city and college, mobile number, and address (optional). The last step offers **Get my work written** or **Earn as a writer**.

`SplashScreen` alone decides which home to show. It follows the user document, so signing in, signing out or a new role changes the screen by itself. Do not navigate to a home from another screen.

## Becoming a writer

```mermaid
stateDiagram-v2
  [*] --> pending: applicant sends the form
  pending --> changes_needed: admin asks for a correction
  changes_needed --> pending: applicant sends it again
  pending --> approved: admin finishes every check
  pending --> rejected
  approved --> suspended: admin stops the writer
```

Nobody becomes a writer without an approved application. The Users tab refuses the Writer role for anyone else. A rejected or suspended person cannot apply again from the same account.

**The applicant gives:** full name, phone, college, course, type of work, pages per day, UPI ID, 2 to 4 handwriting photos, and a photo of a page with their own code written by hand. The code comes from the account, so a photo taken from the internet does not have it. The app adds the phone model, Android version, app version and Android ID.

**The service checks** whether another application has the same phone number, UPI ID or device, and tells the admins (`notification-service/lib/applications.js`).

**The admin does** in Writers > Applications:

1. Call the phone number.
2. Compare the code page with the samples.
3. See the college ID on a video call or in person. **Do not save a photo of it**: files in Cloudinary open for anyone who has the link.
4. If another account matches, find out why.

Approval makes the person a writer and opens the handwriting review. Writers from before this system keep working. They show as **Not verified**, and can use **Verify my writer account** in their profile.

To stop a writer: Writers > the writer > **Stop this writer**. Give their open orders to someone else first.

### Limits

- A different phone, SIM and UPI ID together are not detected. The call and the college ID are what stop that.
- A factory reset changes the Android ID. On iPhone and web, the ID is random.
- Nothing checks the UPI ID or phone number automatically. There is no SMS code yet.

## Colleges

Students build the list. Setup searches checked colleges in the chosen city, by part of the name or by initials (SGSITS). If a college is missing, the student adds it and can continue at once.

A new college is hidden from search until an admin opens Writers > Colleges and either adds it to the list, or joins it to the right one. Joining moves everyone who chose it, and the old spelling leads to the right college from then on.

The document ID is made from the city and name without spaces, dots or capitals, so "SGSITS" and "S.G.S.I.T.S." are one college from the start. `lib/src/utils/place.dart` and `notification-service/lib/place.js` have the same rules and share `test/fixtures/place_cases.json`.

**Once, after the first release:** Writers > Colleges > menu > *Add colleges from existing users*.
