# Class Notes: app details and development

How to download the app and sign in is in [README.md](README.md). This file covers everything else: what the app does, the backend, publishing, and working on the code.

## The app

Classmates sign in and share notes for each **class** and **class day**. Notes can hold text, photos, and PDFs or other files. Each note has threaded comments, likes, and emoji reactions, and updates show up live for everyone.

Any note or comment can be translated into Greek, English or Italian: the translate icon next to a note's title, or **Translate** under a comment. Only the text is translated, for the person who asked; nothing is saved. Downloading a note while it's translated gives the PDF or Word file in that language (title, text, and any comments translated on screen), marked "Translated from Greek to English".

The first time someone signs in on a device, a short swipe-through tour explains the app (admins get an extra page about classes and the join code). It can be replayed any time from **Profile → App tour**.

One Flutter codebase builds the website (GitHub Pages), the Android APK (Releases page), and the iPhone home-screen web app.

Backend: [Supabase](https://supabase.com) free tier (login, database, file storage, live updates). The project URL and publishable key are in [`lib/config.dart`](lib/config.dart). That key is meant to be public: it ships inside the website anyway, and the database's security rules decide who can read or change what.

---

## Backend setup

The database setup script, `supabase/schema.sql`, is **kept only on the owner's computer** and is git-ignored, so it never appears in this repository. It creates the tables, security rules, the private file bucket, live updates, and the join-code check. It is safe to run more than once.

To set up a Supabase project with it:

1. In the Supabase dashboard: **SQL Editor → New query**, paste the whole file, click **Run**.
2. **Emails (sign-up confirmation and password reset)**: Supabase's built-in sender only delivers to your own team's addresses, 2 emails an hour. Connect a free [Brevo](https://www.brevo.com/) account (300 emails a day) instead:
   - In Brevo, verify a sender address (**Settings → Senders, Domains, IPs → Senders**), then generate an **SMTP key** (**Settings → SMTP & API → SMTP**). Use the SMTP key, not an API key.
   - In Supabase, **Authentication → Emails → SMTP Settings → Enable custom SMTP**: host `smtp-relay.brevo.com`, port `587`, username = the Brevo SMTP login (`…@smtp-brevo.com`), password = the SMTP key, sender = the verified address, sender name `Class Notes`.
   - Keep **Authentication → Sign In / Providers → Email → "Confirm email"** on. The join code keeps strangers out; confirmation makes sure each address is real, so password-reset emails reach it.
3. **Authentication → URL Configuration**:
   - Site URL: `https://mpoufi21.github.io/note_making/`
   - Redirect URLs: add `https://mpoufi21.github.io/note_making/**`, plus `http://localhost:*/**` for testing on a PC.
4. **Project Settings → API Keys**: copy the **Project URL** and the **publishable key** into [`lib/config.dart`](lib/config.dart).
5. **Bot protection (CAPTCHA)**: sign-in, sign-up and password reset send an invisible [Cloudflare Turnstile](https://www.cloudflare.com/products/turnstile/) check (free).
   - Cloudflare: **Turnstile → Add widget**, hostname `mpoufi21.github.io`, mode **Invisible**. The site key goes in `AppConfig.turnstileSiteKey` ([`lib/config.dart`](lib/config.dart)).
   - Supabase: **Authentication → Attack Protection → Enable CAPTCHA protection**, provider Turnstile, paste the **secret key**. Turn this on only after the website and APK that send the check are published, or nobody can sign in.

### Push notifications

The app always shows notifications in its bell (new notes, comments, replies, likes and reactions). Each person picks which kinds they want under **Notifications → settings**. Phone and browser push comes on top of that and stays off until the steps below are done:

- **Android** gets push through Firebase Cloud Messaging. The Firebase project is `mpoufi21classnotes`, and its `android/app/google-services.json` is committed.
- **Website and iPhone** use standard Web Push. On iPhone this only works after **Share → Add to Home Screen**.

The database sends each new notification to the [`push`](supabase/functions/push/index.ts) Edge Function, which delivers it to the person's devices. The keys live only on the owner's computer:
- `supabase/.push-keys.json` (git-ignored): the Web Push (VAPID) key pair and the shared `pushSecret`.
- The Firebase service-account key: Firebase → Project settings → Service accounts → Generate new private key.

One-time setup, with a [Supabase access token](https://supabase.com/dashboard/account/tokens) in `SUPABASE_ACCESS_TOKEN`:

```bash
npx supabase functions deploy push --project-ref igejecjoagtgakfgflwk --no-verify-jwt
npx supabase secrets set --project-ref igejecjoagtgakfgflwk \
  PUSH_SECRET="<pushSecret from .push-keys.json>" \
  VAPID_KEYS='<the "vapid" object from .push-keys.json, as JSON>' \
  FCM_SERVICE_ACCOUNT="$(cat <service-account key>.json)"
```

Then, in the SQL Editor:

```sql
update private.settings
set push_url = 'https://igejecjoagtgakfgflwk.supabase.co/functions/v1/push',
    push_secret = '<pushSecret from .push-keys.json>'
where id = 1;
```

The Web Push public key is also in `AppConfig.vapidPublicKey` ([`lib/config.dart`](lib/config.dart)). If you replace the keys, change it in both places. Browsers re-subscribe with the new key on their own.

### Translation

The [`translate`](supabase/functions/translate/index.ts) Edge Function translates a note or comment with [Azure Translator](https://azure.microsoft.com/products/ai-services/ai-translator)'s free tier (F0): 2 million characters a month, and it can't bill. The app sends only the note or comment id; the function reads the text with the classmate's login, so it can only translate what they're allowed to see. When Azure can't translate (the month's quota is used up, Azure is down, or no answer in 10 seconds), the app offers to open the text in Google Translate instead.

One-time setup:

1. Create an Azure account (a card is asked for identity checks only), then a **Translator** resource: pricing tier **Free F0**, a European region such as France Central. Before the free account's 30 days end, upgrade it to pay-as-you-go (**Subscriptions → Upgrade**), or Azure disables it. F0 stays free; create nothing else in that account, and keep a €1 budget alert in **Cost Management → Budgets**.
2. From the resource's **Keys and Endpoint**, add two secrets in Supabase (**Edge Functions → Secrets**): `AZURE_TRANSLATOR_KEY` (KEY 1) and `AZURE_TRANSLATOR_REGION` (Location/Region, e.g. `francecentral`).
3. Deploy, keeping JWT verification on so only signed-in classmates can call it:

```bash
npx supabase functions deploy translate --project-ref igejecjoagtgakfgflwk
```

## Admin

The **first account created is the admin**. As admin (**Profile** tab):
- **Manage classes**: add each class and pick the days it meets (e.g. Tuesday and Thursday). Those days are highlighted in the week bar for everyone.
- **Join code**: view, copy, or change the code classmates need to sign up. Change it from the default right after setup.
- **Members**: see who joined and make co-admins.

## Publishing (automatic)

Every push to `main` runs [`.github/workflows/deploy.yml`](.github/workflows/deploy.yml), which:
- publishes the website to `https://mpoufi21.github.io/note_making/`
- builds `ClassNotes.apk` and attaches it to a new release on the **Releases** page. The app's Profile → "Android app" button links there.

One-time GitHub settings:
- **Settings → Pages → Build and deployment → Source: GitHub Actions**. Free GitHub accounts need the repository to be **public** for Pages.
- Two repository secrets under **Settings → Secrets and variables → Actions** for the Android signing key (next section).

### Android signing key

Android only installs an update over an existing install if both are signed with the same key. The key lives only on the owner's computer (git-ignored):

- `android/app/release.jks`: the key. **Back it up somewhere safe.**
- `android/key.properties`: its password.

| Secret name | Value |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | the whole content of `android/app/release.jks.base64.txt` |
| `ANDROID_KEYSTORE_PASSWORD` | the `storePassword` value from `android/key.properties` |

Without these secrets the workflow still builds, but each APK is signed with a throwaway key, and classmates would have to uninstall before every update.

### Download QR code and updates

[`logo/download-qr.png`](logo/download-qr.png) links to `…/releases/latest/download/ClassNotes.apk`, which always serves the newest APK, so the QR code never needs updating. Inside the app, **Profile → Share with classmates** shows the same QR code (and one for iPhone, linking to the website).

The app checks for a newer release when it opens (at most once an hour). If there is one, it asks to download it and shows **Update available** under Profile → Get the app. Installing the new APK over the old one keeps everyone signed in.

## iPhone: why it's a home-screen web app

Putting a native app on someone else's iPhone requires an Apple Developer account ($99/year) and a Mac to build it. The website is an installable web app (PWA): after **Share → Add to Home Screen** it gets its own icon and opens full screen with no browser bars.

The `ios/` folder is ready if that changes: build on a Mac with `flutter build ipa` and distribute through TestFlight.

## Working on the app

```bash
flutter pub get
flutter run -d chrome            # website on your PC
flutter run                      # on a connected Android phone
flutter build apk --release      # APK in build/app/outputs/flutter-apk/
flutter build web --release --base-href /note_making/
```

To point a build at a different Supabase project without editing `config.dart`:
`--dart-define=SUPABASE_URL=... --dart-define=SUPABASE_KEY=...`

The bot check only accepts `mpoufi21.github.io`, so sign-in from `flutter run -d chrome` needs Cloudflare's test key:
`--dart-define=TURNSTILE_SITE_KEY=1x00000000000000000000AA`. While CAPTCHA protection is on in Supabase, the test key's tokens are rejected: test sign-in on the published site instead.

App icon: replace `logo/Class Notes.png`, then `dart run tool/make_icons.dart && dart run flutter_launcher_icons`.

### Project layout

- `lib/repo.dart`: every Supabase call (auth, notes, files, comments, likes, notifications, realtime)
- `lib/screens/`: days (home), classes, note detail and comments, composer, notifications, profile and admin, sign-in, app tour
- `lib/push.dart`: push on/off for this device; `push_android.dart` (Firebase) and `push_web.dart` (Web Push) do the platform part
- `lib/captcha.dart` (phones) and `captcha_web.dart` (website): the Cloudflare Turnstile bot check sent with sign-in, sign-up and password reset
- `web/sw.js`: the service worker that shows web push notifications
- `supabase/functions/push/`: the Edge Function that sends push to Android (FCM) and browsers (Web Push)
- `lib/translation.dart` and `lib/widgets/translate.dart`: the translate menu on notes and comments; `supabase/functions/translate/` is the Edge Function that calls Azure Translator
- `lib/widgets/`: note card, like and reaction controls, shared bits
- `lib/config.dart`: Supabase project URL and key, website and APK links

## Free-tier limits

- Supabase pauses a free project after **7 days with no activity**. Open the dashboard and click **Restore** to wake it. Regular class use keeps it awake.
- Free storage: 500 MB database and 1 GB of files. Photos are resized to at most 2400 px before upload. Each file can be up to 20 MB.
- Auth emails go through Brevo's free plan: 300 a day. Supabase allows 30 auth emails an hour by default (**Authentication → Rate Limits**).
- Translation: Azure's free tier allows 2 million characters a month, about 4,000 translations of a typical note. Each translation counts, even of a note someone else already translated. Past the limit, the app offers Google Translate until the quota resets.
