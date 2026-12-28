# Build, test and release

Do the parts in order. Commands run on your own computer, in the project folder.

## 1. Before you start

Install Flutter 3.35.6, Android Studio (it includes the Android SDK and Java 17), Node 20 and the [Shorebird CLI](https://docs.shorebird.dev). Then check:

```bash
flutter doctor
```

**`.env`** ships inside the app. It needs only the Cloudinary names and the Razorpay key **ID**. Never put a Razorpay secret in it.

Changing the live key ID needs a new app version, because the ID is inside the app. Payments in older versions stop when the old key is turned off.

## 2. Test on a phone, without touching real users

Create a second Firebase project, for example `assignmates-test`. In it, turn on Google sign-in and create a Firestore database. Then:

```bash
dart pub global activate flutterfire_cli
```

```bash
flutterfire configure --project=YOUR_TEST_PROJECT --platforms=android --android-package-name=in.notesmates.assignmates
```

This changes `lib/firebase_options.dart` and `android/app/google-services.json`. **Do not commit them.** Put an `rzp_test_` key in `.env` too.

Send the rules to the test project:

```bash
npx firebase-tools@14 deploy --only firestore:rules --project YOUR_TEST_PROJECT
```

Google sign-in needs your computer's SHA-1. Print it, add it in Firebase > Project settings > Your apps, then run `flutterfire configure` again:

```bash
keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android
```

On Windows, the file is `%USERPROFILE%\.android\debug.keystore`.

Start the notification service with a service-account key **from the test project** (see [its README](../notification-service/README.md)). Without it, offers, chat and duplicate checks do not work.

```bash
cd notification-service && npm install && npm start
```

Uninstall the Play Store version from the phone, connect the phone by USB, and run:

```bash
flutter run
```

If an order list stays empty, the log shows a link that creates the missing Firestore index. To make the first admin, open Firestore and set `role` to `admin` in that person's `users` document.

### What to try

Use three Google accounts: student, writer and admin.

- [ ] Writer applies. Admin sees the application, finishes the checks and approves. The writer lands on the writer home.
- [ ] Admin approves handwriting samples in Writers.
- [ ] A second account applies from the same phone. The admin sees the duplicate warning.
- [ ] Student adds a new college. Admin approves it, and then it shows in search.
- [ ] Student orders with a PDF, a photo and a voice note.
- [ ] Admin sets the price and pay. The writer gets an offer alert, taps it with the app closed, and accepts.
- [ ] Student pays 50% with a test card. Writer uploads proof. Student accepts and pays the rest. Admin completes the order.
- [ ] Chat works both ways, and a phone number is blocked.
- [ ] Student signs out and someone else signs in. The second person gets no alerts for the first.
- [ ] Call and WhatsApp buttons open.

When you finish, go back to the live project:

```bash
git checkout -- lib/firebase_options.dart android/app/google-services.json
```

Put the live key ID back in `.env`, and check that `flutterfire` left nothing else behind with `git status`.

## 3. Signing key

The Play Store accepts only the key that signed the earlier releases. Find that `.jks` or `.keystore` file; whoever uploaded the last version has it. If it is lost, ask for an **upload key reset** in Play Console, under App signing.

Put the file in `android/` and create `android/key.properties`:

```
storeFile=your-key.jks
storePassword=...
keyAlias=upload
keyPassword=...
```

Git ignores both files. Keep a copy of them, and the passwords, somewhere safe. Without `key.properties`, the build uses the debug key, which the Play Store refuses.

## 4. Build

Raise the version in `pubspec.yaml`. The number after `+` must be higher than the latest one in Play Console, for example `1.1.0+5`.

An APK to install or share by hand:

```bash
flutter build apk --release
```

The file is `build/app/outputs/flutter-apk/app-release.apk`. If Google sign-in fails in it, add the SHA-1 of your signing key to the live Firebase project.

The Play Store wants an app bundle (`.aab`), not an APK. This command prints where it saved it:

```bash
shorebird release android --flutter-version=3.35.6
```

## 5. Go live, in this order

1. **Back up.** Copy the current rules from Firebase console > Firestore > Rules into a file.
2. **Notification service.** Merge the pull request. If Render deploys from `main`, that updates the service. The log must say `Starting Firestore Listener`. Free Render services sleep, which delays offers and chat, so use a paid instance.
3. **Rules:**

    ```bash
    npx firebase-tools@14 deploy --only firestore:rules --project YOUR_LIVE_PROJECT
    ```

    Students and admins on the old app can carry on. Writers on the old app cannot use Start Work, which is no longer needed.
4. **Play Console.** Upload the `.aab` to **Internal testing** and install it from there. Update **Data safety**: name, phone number, photos, UPI ID and device ID. Then release to a small share of users, and to everyone a day or two later.
5. **In the app, as admin.** Writers > Colleges > menu > *Add colleges from existing users*, once. Approve samples for current writers; until then, students see none.

If something goes wrong, stop the rollout in Play Console and publish the saved rules again.

## Later updates

A small change in Dart code only can go out without the Play Store. Use the version people have installed:

```bash
shorebird patch --platforms=android --release-version=1.1.0+5
```

Changes to `android/`, plugins or assets need parts 4 and 5 again. The writer applications are such a change.
