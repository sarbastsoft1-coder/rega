# REGA — iPhone (IPA) builds

**An `.apk` is Android-only. An iPhone cannot install it.** iPhone needs an `.ipa`.
iOS apps can only be compiled on macOS with Xcode, so this Windows PC builds them
on a **free cloud Mac** (GitHub Actions) and you install the result with
**Sideloadly** using your normal (free) Apple ID.

Three apps are covered, one per role:

| Role | App folder | Bundle ID | Artifact |
|---|---|---|---|
| Customer | `rega/` | `iq.rega.customer` | `REGA-Customer-…-unsigned.ipa` |
| Seller / Vendor | `rega_froshyar/` | `iq.rega.vendor` | `REGA-Vendor-…-unsigned.ipa` |
| Driver / Delivery | `rega_delivery/` | `iq.rega.delivery` | `REGA-Delivery-…-unsigned.ipa` |

---

## 1) Build the IPA (free, no Apple Developer account)

1. Open <https://github.com/sarbastsoft1-coder/rega/actions>
2. Pick **iPhone IPA (unsigned)** → **Run workflow**
   - `app`: `all` (all three) or one of `customer` / `vendor` / `delivery`
   - `api_host`: the API URL your iPhone can reach (see §3)
3. Wait ~20–30 minutes (three apps run in parallel on macOS runners).
4. Open the finished run → **Artifacts** → download
   `REGA-Customer-1.0.<n>-unsigned`, same for Vendor / Delivery.
5. Unzip the artifact — inside is the `.ipa` file.

The workflow intentionally builds **unsigned** (`flutter build ios --no-codesign`):
no certificate or Apple account is needed in the cloud. Signing happens on your
PC in the next step.

> A push that touches `.github/workflows/ios-ipa.yml` also starts an `all` build.

**Last verified run:** <https://github.com/sarbastsoft1-coder/rega/actions/runs/46872735998>
produced all three IPAs at version `1.0.8`, each containing `Payload/Runner.app`
and carrying no read-only entries.

### Permissions inside the IPA

Xcode copies `ScreenPreventerKit.framework/ScreenPreventerKit` with mode `0555`.
Signing tools rewrite each Mach-O in place, so that read-only executable fails
with `Permission denied (os error 13)` while re-signing. The packaging step now
normalizes the tree before zipping:

```bash
chmod -R u+rwX dist/Payload
find dist/Payload -type d -exec chmod 755 {} +
find dist/Payload -type f -path "*.framework/*" -perm -0100 -exec chmod 755 {} +
```

After the archive is written, the job lists every entry's ZIP mode and **fails**
if any entry lacks the owner-write bit, so a regression can never reach you.
Framework binaries end up `0755`, data files `0644`, directories `0755`.

### App installs but closes instantly (launch crash)

`AppDelegate` used to call `FirebaseApp.configure()` unconditionally. When the
bundle has no `GoogleService-Info.plist` — or a placeholder one — Firebase raises
an Objective-C exception and iOS terminates the process, so tapping the icon
flashes back to the home screen.

Current behaviour:

- `Runner.app` gets the plist during packaging **only if it is a real config**
  (an app id containing `000000000000` is treated as a placeholder and skipped).
- `configureFirebaseIfUsable()` verifies the bundled file before configuring;
  otherwise Firebase stays disabled and only an `NSLog` line is written.
- `PushNotifications.init()` cannot block `runApp`; failures are logged.

Push notifications therefore need a real Firebase project: run
`flutterfire configure` for the three bundle ids, commit each
`GoogleService-Info.plist`, and rebuild. Until then the apps work without push.

---

## 2) Install on the iPhone with Sideloadly (free Apple ID)

1. Install **iTunes** on Windows from <https://www.apple.com/itunes/download/win64>
   (the Apple installer — **not** the Microsoft Store version). Sideloadly needs
   the Apple Mobile Device drivers it installs.
2. Install **Sideloadly** from <https://sideloadly.io/>.
3. Connect the iPhone by USB, tap **Trust** on the phone, and enter the passcode.
4. On iOS 16+: iPhone → **Settings → Privacy & Security → Developer Mode → On**,
   then reboot and confirm.
5. Drag the `.ipa` into Sideloadly. Enter your **Apple ID** (a normal free one is
   fine; an app-specific password is required if 2FA is on).
6. Click **Start** and wait for “Done”.
7. On the iPhone: **Settings → General → VPN & Device Management** → tap your
   Apple ID → **Trust**.
8. Repeat for the other two `.ipa` files (seller, driver).

### Free Apple ID limits

| | Free Apple ID (Sideloadly) | Apple Developer Program ($99/yr) |
|---|---|---|
| Install on your iPhone | Yes | Yes |
| TestFlight / App Store | No | Yes |
| How long it works | **~7 days**, then re-sign | 1 year |
| Devices | a few personal devices | up to 100 per device family |
| Apps signed at once | 3 per Apple ID | many |

After ~7 days the icon stops opening — reopen Sideloadly and sign the same
`.ipa` again (same Apple ID). Nothing is lost; app data stays on the phone.

### Known limitation of free signing

- **Push notifications** (Firebase/APNs) need a paid Apple Developer account and
  an APNs key. In-app polling still works; lock-screen push will not.
- Paid alternative: Apple Developer Program → the signed workflows in
  `codemagic.yaml` (set your team/certificates in Codemagic) or Xcode →
  TestFlight.

---

## 3) API host (the app must reach your backend)

`api_host` is compiled into the app with `--dart-define=REGA_API_HOST=…`.

- Public HTTPS (default): `https://api.72.60.38.165.sslip.io`
- Same Wi-Fi as your PC: `http://YOUR-PC-LAN-IP:8001` and run
  `php artisan serve --host=0.0.0.0 --port=8001`
- Never `127.0.0.1` — that is the phone itself.

The **driver app** has App Transport Security locked to HTTPS
(`NSAllowsArbitraryLoads = false`), so a plain `http://` LAN address only works
for the customer and seller apps.

Optional: pass `mapbox_token` if you have a Mapbox public token (`pk.…`).
Empty = the apps use the free ESRI raster tiles, which is the default.

---

## 4) No signing at all? Use the web app

The same apps also build for web. In Safari on the iPhone: open the site →
Share → **Add to Home Screen**. It behaves like an app, never expires, and needs
no Apple ID. Good for testing; the IPA is needed for a real installable app.

---

## Repo changes behind this setup

- `.github/workflows/ios-ipa.yml` — builds a real `.ipa` (`Payload/Runner.app`)
  per app, verifies the bundle id, uploads artifacts.
- `mapbox_maps_flutter` removed from the three apps: the native Mapbox SDK needs
  a secret download token for CocoaPods and was not used (maps render through
  `flutter_map` + `MapboxTiles`). This unblocks `pod install` on the cloud Mac
  and shrinks the apps.
- `rega_map_styles.dart` (×3) — dropped the unused native-Mapbox helpers, kept
  the `RegaMapStyleId` enum and labels.
