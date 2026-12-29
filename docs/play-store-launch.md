# Play Store launch checklist

Status as of 2026-10-29. Package `com.crn.usync`, version name from `pubspec.yaml` (1.1.0). **Verified** means checked in the repo or on the live Supabase project on that date; everything marked ☐ still has to be confirmed or done, most of it in Play Console, which this file cannot see.

Sign-in is Google only. Play does not require any other sign-in method. (Apple's App Store is stricter, see "iOS" at the end.) Read this together with [release-encryption.md](release-encryption.md), which covers the end-to-end-encryption rollout.

## 1. What is already in place (verified)

- ✅ Release pipeline: `.github/workflows/release-android.yml` builds a signed `.aab` (`flutter build appbundle --release`, obfuscated, symbols kept as an artifact for 90 days) and uploads it with `r0adkll/upload-google-play`. A push to `main` that changes app code goes to the **internal** track; run it by hand from the Actions tab to pick `alpha`, `beta` or `production`. Runs 6 to 10 succeeded; run 11 (PR #8) was in progress.
- ✅ Account deletion in the app: Settings → Danger Zone → Delete Account (`delete_my_account`), and a section "6a. How to delete your account and data" in the privacy policy.
- ✅ Privacy policy hosted at `https://kumaranuket123.github.io/usync/privacy-policy.html` (`AppConstants.privacyPolicyUrl`), also linked inside the app and on the login screen.
- ✅ `android:allowBackup="false"`.
- ✅ Update gate: `app_config.min_supported_build` is **6** and `update_url` is set, so an out-of-date install shows the update screen.

## 2. Things that can block or break the launch

### 2.1 Google sign-in on the Play-signed build ☐ (most likely to fail)
Play re-signs the app with its own **app signing key**. Google sign-in only works if that key's SHA-1 is registered on the Android OAuth client in Google Cloud Console (APIs & Services → Credentials), in addition to the upload key's (`6B:47:63:FF:92:23:47:E5:06:88:1A:37:EF:07:0C:45:47:41:43:A3`).
- ☐ Play Console → Setup → App signing: copy the **app signing key** SHA-1 and add it to the OAuth client.
- ☐ OAuth consent screen is **In production** (otherwise only listed test users can sign in). Email and profile scopes need no Google verification.
- ☐ Install the build from the internal track on a phone that never had the Drive APK and sign in end to end.
- The web client ID in `lib/core/constants/google_config.dart` must also be the one set in Supabase (Auth → Providers → Google).

### 2.2 Background location declaration ☐
`AndroidManifest.xml` declares `ACCESS_BACKGROUND_LOCATION`. Play treats it as a sensitive permission: Play Console → App content → **Sensitive permissions** needs a declaration with a core-feature justification and a short demo video, and the app must show a prominent in-app disclosure before asking. A missing or weak declaration is a common rejection reason.
- ☐ Decide: keep it (fill the declaration form, record the video of the "ask for a fresh location" flow, check the disclosure wording) or remove the permission and background locate for the first release.
- The feature is opt-in and the partner is always told when you are located; say so in the declaration.

### 2.3 Signing key: Drive-APK users cannot update in place ☐
The testers' APKs were signed with the **upload key**. A Play install is signed with the **app signing key**. If these differ, Android refuses to update one over the other, so those testers must uninstall and reinstall. Uninstalling removes the phone's encryption keys, so they need their **recovery phrase** (Profile → Security) or approval from the partner's phone to read their history.
- ☐ Decide at the first release whether Play App Signing uses a Google-generated key or your existing one (Play lets you import it when enrolling). Reusing it keeps in-place updates and the already-registered SHA-1, but is a one-time choice.
- ☐ If testers will reinstall, tell them to confirm their recovery phrase first.

### 2.4 Build numbers ☐
CI overrides the build number with the workflow run number (`--build-number="$GITHUB_RUN_NUMBER"`); the `+N` in `pubspec.yaml` is **ignored for CI builds**. The Drive APKs were 1.0.1+5 and 1.1.0+6, so a Play build can share a number with a Drive build.
- The app compares the **installed build number** to `min_supported_build`. Never set the minimum higher than the build you have actually published, or every Play install gets the update-required screen.
- Before raising the minimum, read the real number: Play Console → App bundle explorer, or the run number of the release workflow.
- Play requires each upload's version code to be higher than the last one; the run number only goes up, so this holds.

### 2.5 Production access for a new developer account ☐
A personal developer account created after late 2023 must run a **closed test with about 12 testers for 14 days** before it can apply for production. Organization accounts do not. Confirm the current rules in Play Console (Dashboard → "Release your app"). If this applies, start the closed test early: it is the longest step.

## 3. Play Console setup

### 3.1 Store listing ☐
- ☐ App name, short description (80 characters), full description.
- ☐ Icon 512×512, feature graphic 1024×500, at least 2 phone screenshots (portrait; use real screens: Home, Canvas, Activity, a game, Profile).
- ☐ Category and contact email (must match the privacy policy). Website is optional.
- ☐ Store listing URL: once it exists, change `AppConstants.appDownloadUrl` (still a Google Drive link) so the invite message sends people to Play.

### 3.2 App content ☐
- ☐ **Privacy policy URL**: the one above. Open the published page and check the developer name, contact email and effective date are real (the release checklist once listed placeholders `[DEVELOPER / COMPANY NAME]` and `[CONTACT EMAIL]`).
- ☐ **Data safety form.** It must match the privacy policy and the app. Declare at least: email and name (from Google, account management), approximate and precise location (shared with your partner), photos and drawings, push tokens/device IDs, notification content, and **health info** (optional period and symptom entries from the Cycle feature: collected, shared with the partner only, end-to-end encrypted, optional, deletable; the partner can add entries only if the tracker opts in). Also answer the Health apps declaration truthfully (see the Ads and categories line): Cycle is a period tracker. Data is encrypted in transit; say that you provide a way to request deletion. Content is end-to-end encrypted, but metadata is not (see [security.md](security.md)). The optional chat backup sends chat messages, photos and voice notes, end-to-end encrypted, to the user's own Google Drive (user-initiated, off by default, deletable): check how Play's current definitions of collection and sharing apply to it, and declare messages and audio accordingly.
- ☐ **Account deletion**: Play asks for a **web URL** where people can request deletion, in addition to the in-app option. The privacy policy anchor `#delete-account` can be used if it explains how to request deletion without the app; check that it does, and that it works for someone who has already uninstalled.
- ☐ **App access**: reviewers need a login and a paired couple. Give two test Google accounts and instructions to pair them (invite code), or two accounts that are already paired. Keep them in working order; delete test data before release.
- ☐ **Content rating** questionnaire (user-generated drawings and pictures are shared only between the two partners; no public content).
- ☐ **Target audience**: adults. Not designed for children.
- ☐ Ads: none. News app, financial features: none. Health: the optional Cycle tracker (period and symptom log, not medical advice); check Play's Health apps declaration. Government app: no.
- ☐ **Permissions declared**: location (foreground and background, see 2.2), notifications, biometric, boot completed (reminders). Be ready to explain each.
- ☐ Target API level: Flutter's default (`flutter.targetSdkVersion`) is normally current; confirm Play Console shows no "target API level" warning on the uploaded bundle.

### 3.3 Release track ☐
- ☐ Internal testing: install on two phones, run the two-phone checks in [release-encryption.md](release-encryption.md) and the games checks in PR #7.
- ☐ Closed test (if 2.5 applies), then **Production**. Use the workflow's `production` track or promote the tested bundle in Play Console.
- ☐ Release notes for the first release.
- ☐ Staged rollout (for example 20%) for the first production release.

## 4. Before every release

- [ ] `fvm flutter analyze` and `fvm flutter test` pass (CI runs them in `ci.yml`).
- [ ] Any Supabase migration the new build needs is applied **before** the build reaches users, and one that older builds cannot handle waits until the minimum build is raised (see release-encryption.md step 7 and 8).
- [ ] Edge Functions redeployed if their source changed (`send-push`).
- [ ] Smoke test the Play build: Google sign-in, pair, a mood, a doodle, a game, a push notification.
- [ ] Raise `app_config.min_supported_build` only after the new build is live and only to a number that has actually been published (2.4).

## 5. After launch

- Watch Play Console → Android vitals (crashes, ANRs) and pre-launch report.
- Keep the obfuscation symbols from the release workflow artifact (90 days) to read stack traces; upload `build/symbols` to Play Console's deobfuscation files for each release if you want readable crashes there.
- Re-run the checks in release-encryption.md ("After the release").

## iOS (not part of this launch)

The app is built for iOS too, but this checklist is Play only. Apple's guideline 4.8 generally requires an equivalent privacy-focused sign-in (for example Sign in with Apple) whenever an app offers Google sign-in, so a Google-only iOS submission is likely to be rejected. Check Apple's current guidelines before planning an iOS release. `GOOGLE_IOS_CLIENT_ID` is not set by default.
