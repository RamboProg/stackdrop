# Stack Drop for iOS: what needs your accounts

The code builds and its tests run in GitHub Actions (`.github/workflows/ios.yml`) without any of
this. Each step below unlocks one feature on a real iPhone. Until a step is done, the app keeps
working without that feature, the same way the Android app does.

## 1. Apple Developer account and the App Store Connect app

1. Join the [Apple Developer Program](https://developer.apple.com/programs/) (US$99 a year).
2. **Certificates, Identifiers & Profiles → Identifiers → +**. Choose **App IDs**, then **App**,
   and enter the bundle ID `com.stackdrop.towers`. Turn on the capabilities **Sign in with Apple**
   and **App Attest**.
3. [App Store Connect](https://appstoreconnect.apple.com) → **Apps → + → New App**. Choose iOS,
   name it "Stack Drop", and pick the bundle ID from step 2.
4. **Monetization → In-App Purchases → +**. Choose **Non-Consumable** with product ID `premium`.
   Use the same price and description as on Play ("No ads · 2× gems · Gilded theme").
5. Sign the **Paid Apps agreement** under Business. In-app purchases don't work without it.

## 2. A Mac for signing and uploading

You need one of these to sign the app, run it on your phone and upload it:

- your own Mac, with Xcode from the App Store;
- a cloud Mac (MacinCloud, MacStadium, AWS EC2 Mac);
- Xcode Cloud. It comes with the developer account and includes 25 free hours a month.

On the Mac:

```
brew install xcodegen
cd ios && xcodegen generate && open StackDrop.xcodeproj
```

Then go to **Signing & Capabilities** and pick your team.

## 3. Firebase (accounts, leaderboards, friends, cloud save)

1. Firebase console → Project settings → **Add app → iOS**, with bundle ID `com.stackdrop.towers`.
2. Download `GoogleService-Info.plist` into `ios/StackDrop/`. Like `google-services.json` on
   Android, it holds no secrets and can be committed.
3. In `ios/Config/Shared.xcconfig`, set `GOOGLE_REVERSED_CLIENT_ID` to the `REVERSED_CLIENT_ID`
   value from that plist (it starts `com.googleusercontent.apps.`).
4. **Authentication → Sign-in method → Apple → Enable.** For a native iOS app no Services ID is
   needed.
5. **App Check → Apps → your iOS app → App Attest → Register.** For debug builds, run the app
   once, copy the debug token it logs, and add it under **Manage debug tokens**.
6. Nothing changes in `backend/`. The functions already accept tokens from any App Check provider.

## 4. AdMob (ads)

1. AdMob → **Apps → Add app → iOS**.
2. Create the same five ad units as on Android: Banner, Rewarded, Interstitial, Rewarded high
   value and Interstitial high value. Give both high value units a high eCPM floor.
3. Put the App ID and the five unit IDs in `ios/Config/Release.xcconfig`. Debug builds always use
   Google's test IDs.
4. **Privacy & messaging**: publish a GDPR message for the iOS app, and an **IDFA explainer**
   message if you want one shown before Apple's tracking prompt.
5. Add Google's full SKAdNetwork list to `SKAdNetworkItems` in `ios/StackDrop/Info.plist`
   (AdMob's iOS quick-start lists the current IDs). Only Google's own ID is there now.
6. Add the same `app-ads.txt` line to the website, as for Android.

## 5. App Store listing

- **Privacy policy URL**: the same page as for Play (`site/privacy`).
- **App Privacy** answers: identifiers (device ID, for ads), usage data, crash data, and user ID
  plus name (accounts).
- **Account deletion**: done in the app (Profile → Delete account), which App Review requires.
- **Screenshots**: 6.9" and 6.5" iPhone. CI uploads simulator screenshots as the
  `ios-screenshots` artifact on every run.

## 6. Uploading a build

On the Mac, in Xcode: **Product → Archive → Distribute App → App Store Connect**. Then add
yourself as a tester in TestFlight. Raise `CURRENT_PROJECT_VERSION` in `ios/project.yml` for every
upload. Change `MARKETING_VERSION` when players should see a new version number.
