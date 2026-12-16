# Release: iPhone and TestFlight

There are two ways to build for the iPhone: with Xcode on a Mac, which is the normal way, or on
GitHub Actions when no Mac is at hand. Both use the same Godot version and the same export preset.

## On the Mac with Xcode

In the project's folder on the Mac:

| Command | Does | Needs |
|---|---|---|
| `Tools/build_ios.sh` | Makes the Xcode project and opens it: connect the iPhone, pick it at the top of the window, press Run | Xcode signed in with your Apple account |
| `Tools/build_ios.sh upload` | Builds the app and sends it to TestFlight | The same, and the app record below |
| `Tools/build_ios.sh check` | Builds the app without signing and checks it | Nothing |

- **First time:** install Xcode from the App Store, open it once, then sign in under Xcode →
  Settings → Accounts. The script asks for your Team ID once and keeps it outside the repository.
  It downloads Godot and the export templates if the right version is missing (more than 1 GB).
- **First time on an iPhone:** turn on Settings → Privacy & Security → Developer Mode on the phone.
  The switch is there once the phone was connected to Xcode.
  The app from Xcode replaces the one from TestFlight, since both have the same bundle id.
- It builds the files as they are on the Mac, committed or not. Pull first, and run the smoke test
  before an upload (see README): the script builds, it does not test.
- The script works on a copy in `~/Library/Caches/siege-squad-ios`. Changes made in the Xcode
  project are gone after the next run. The logs are there too.
- **Build number:** Xcode asks App Store Connect for the next free one at the upload. GitHub uses
  its own run number, which may then be too low. Raise `config/version` in `project.godot` before
  going back to GitHub, the numbers start over with each version.

## On GitHub

The workflow starts by hand only, and only once its file is on `main`.

| `iOS TestFlight` ([ios-testflight.yml](../.github/workflows/ios-testflight.yml)) | Makes | Needs |
|---|---|---|
| Dry run **on** (default) | An unsigned iPhone build, then throws it away: checks that the whole chain works | Nothing |
| Dry run **off** | A signed build in TestFlight | The setup below |

Godot's version and checksums are in [setup-godot/action.yml](../.github/actions/setup-godot/action.yml).

### Running it

GitHub → Actions → **iOS TestFlight** → **Run workflow** → branch `main` → set or clear "Dry run" → **Run workflow**.

- Run the smoke test first (see README): the workflow builds, it does not test.
- The build number is the run number of the workflow, so it goes up with every new run. To try
  again after an upload, start a new run; "Re-run jobs" keeps the old number, which Apple rejects
  if that build already arrived.
- The version testers see is `config/version` in `project.godot`.
- If a run fails, its page has an artifact with the logs (7 days).
- "The job was not acquired by Runner": GitHub had no free Mac for 15 minutes. Start a new run and
  pick `macos-26-intel` under "Mac to build on": same Xcode, its own queue.

## One-time setup for TestFlight

Steps 1 to 3 are for both ways, 4 and 5 only for GitHub.

1. Join the [Apple Developer Program](https://developer.apple.com/programs/enroll/) (99 USD a year).
2. [Register the bundle id](https://developer.apple.com/help/account/identifiers/register-an-app-id/):
   developer.apple.com → Certificates, Identifiers & Profiles → Identifiers → **+** → App IDs →
   Explicit App ID `com.maxroth.siegesquad`. No extra capabilities.
3. [Create the app record](https://developer.apple.com/help/app-store-connect/create-an-app-record/add-a-new-app/):
   App Store Connect → Apps → **+** → New App → iOS, name, language, the bundle id from step 2, an
   SKU of your choice. The name must be free in the whole App Store; under the icon on the phone
   stands `config/name` of `project.godot`, whatever the record is called.
   The record is called "Siege Squad: Idle Battle", because "Siege Squad" alone was taken.
4. [Create an API key](https://developer.apple.com/documentation/appstoreconnectapi/creating-api-keys-for-app-store-connect-api):
   App Store Connect → Users and Access → Integrations → App Store Connect API → Team Keys, role
   **Admin** (developers report that lower roles fail with "Cloud signing permission error";
   individual keys can't do provisioning). One team key works for every app of the team. The `.p8`
   file can be downloaded only once.
5. Add four repository secrets: GitHub → Settings → Secrets and variables → Actions → **New repository secret**.

| Secret | Value |
|---|---|
| `APPLE_TEAM_ID` | The 10-character Team ID of your developer.apple.com account |
| `ASC_KEY_ID` | Key ID, next to the key |
| `ASC_ISSUER_ID` | Issuer ID, on the same page |
| `ASC_KEY_P8_BASE64` | The `.p8` file as Base64, or its plain text |

The run checks the key before it builds anything. An Admin key can change everything in the Apple
account: keep the `.p8` out of the repository and revoke the key on the same page if it leaks.

**This repository is public.** Secrets stay secret: GitHub never shows them, and the workflow
starts only by hand, by somebody with write access, never from a fork or a pull request. Keep it
that way: no `pull_request` trigger in this file. Everybody can read the runs' logs, so nothing
private is printed there and Apple's own distribution logs are not kept.

## Testers

App Store Connect → the app → TestFlight. Builds can be tested for 90 days.

- **Internal** (up to 100): people who are users in your App Store Connect account. Internal
  Testing → **+** → name the group, turn on automatic distribution → Invite Testers. No review.
- **External** (up to 10,000): anyone, by email or public link. Needs an internal group first, a
  feedback address and contact details. Apple reviews the first build of a version before testing starts.

## Cost

Nothing: [GitHub's runners](https://docs.github.com/en/billing/concepts/product-billing/github-actions)
are free for public repositories, macOS included. Were the repository private, a macOS minute would
cost 0.062 USD (December 2026). A job is cut off after 30 minutes.

## What the iPhone needs from the game

- **Time in the background.** iOS suspends an app instead of closing it. `Profile.meta` measures
  that time and the battle pays it as offline gold on return, without opening the pause menu.
- **Notch and home bar.** Full-screen UI sits in a `SafeAreaContainer`. To look at any screen at an
  iPhone's size on the desk, use `Tests/ScreenshotTool.tscn` with `safe=`; its script's header has
  the sizes.
- **Nothing that can't be bought.** Without a real `StoreProvider` a release build hides the
  products, and the shop button when the shop would be empty.
- **Texture format.** `import_etc2_astc` stays on, Godot's iOS export requires it.
- **App icon and launch image:** `Assets/Art/Source/app_icon.py` draws both into `Assets/AppIcon/`.
  The icon has no transparency and no rounded corners, iOS cuts them itself.

## Choices and limits

- **iPhone only.** iPads run it as an iPhone app. A native iPad version has to cope with resizable
  windows and every orientation. It can be added later, while developers report that it can't be
  removed once published.
- **Xcode 26, not 27.** Apple requires Xcode 26 or later. Apps built with the iOS 27 SDK are resized
  by the system even with `UIRequiresFullScreen`. Test the layout for that before switching
  the runner to `xcode-27`. **This has a deadline:** App Store Connect warns that from April 2027 it
  only takes apps built with the iOS 27 SDK (Xcode 27 or later).
- **60 frames a second**, also on 120 Hz iPhones (`allow_high_refresh_rate=false`), for battery and heat.
- **Signing** happens only at upload, with a certificate Apple keeps. The build before it is always
  unsigned, so the dry run tests everything except signing and upload.
- **Privacy:** the manifest declares file timestamps, boot time and disk space, which the engine
  uses, and no data collection. The texts for camera, microphone and photos are there because Godot
  always lists these keys and Apple wants no empty ones.
- **Exporting from the editor** gives an Xcode project, not an IPA (`export_project_only`), and
  needs the Team ID typed into the preset. Don't commit it.
- **Script errors:** Godot exports a project with broken scripts without complaint. The workflow
  looks for them in the log and stops, but a script that nothing loads during the export can slip
  through. The smoke test is what catches those.
- **Android and Web** presets carry the name and id, but no icons, signing or workflow.
