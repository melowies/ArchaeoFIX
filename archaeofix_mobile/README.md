# ArchaeoFIX Mobile

Flutter mobile starter for ArchaeoFIX, an archaeological ceramic fragment tracking and matching system.

## Stack

- Flutter
- Provider
- GoRouter
- Dio
- flutter_secure_storage
- flutter_dotenv
- image_picker
- mobile_scanner

## Structure

```text
lib/
  app/
    router/
    theme/
  core/
    config/
    constants/
    network/
    storage/
    utils/
  features/
    auth/
    home/
    fragments/
    upload/
    qr/
    settings/
  shared/
    widgets/
```

## Included flows

- Splash flow with secure-token bootstrap
- JWT login structure
- Fragment listing via provider + repository + service
- Fragment creation form
- Image selection from camera/gallery
- Multipart upload preparation
- QR scanning screen
- Settings placeholder for session and environment info

## Environment setup

1. Copy `.env.example` to `.env`
2. Set your backend base URL

Example:

```env
API_BASE_URL=http://10.0.2.2:8000/api/v1
```

Use `10.0.2.2` for the Android emulator. For a physical Android device, use
your computer's Wi-Fi/LAN IPv4 address instead, for example:

```env
API_BASE_URL=http://192.168.1.89:8000/api/v1
```

The backend must also allow that host and should be started with
`python manage.py runserver 0.0.0.0:8000`. `127.0.0.1` inside a phone is not
your computer.

If `.env` is missing, the app falls back to `.env.example` so the project can still boot with placeholder configuration.

## Run

```bash
flutter pub get
flutter run
```

If `flutter pub get` shows a Windows symlink support error for plugins, enable Developer Mode once:

```powershell
start ms-settings:developers
```

That is a local Windows setup issue, not a project code issue.

If `flutter run` fails on Windows with an `aapt` error about `Illegal byte sequence`, run Flutter from the ASCII short path instead. This project includes a helper script:

```powershell
.\run_android.ps1 -DeviceId emulator-5554
```

That script resolves the short `8.3` path automatically before calling `flutter run`.
You can also override the API host without editing `.env`:

```powershell
.\run_android.ps1 -DeviceId <device-id> -ApiBaseUrl http://192.168.1.89:8000/api/v1
```

## Backend assumptions

The mobile app is prepared for endpoints like:

- `POST /auth/login/`
- `POST /auth/refresh/`
- `GET /auth/me/`
- `GET /fragments/`
- `POST /fragments/`
- `POST /fragments/{id}/images/upload/`

## Permission notes

This project includes the required platform permission entries for:

- camera access
- photo library / gallery access
- QR scanner camera usage

If you add extra plugins later, review Android and iOS permissions again.

## Platform identifiers

- Android application ID: `com.archaeofix.mobile`
- iOS bundle identifier is still managed from Xcode project settings and should be set before release builds.

## Recommended next steps

1. Connect the login flow to your real Django JWT endpoint.
2. Align fragment request/response payloads with the backend serializers.
3. Replace the fragment ID text field in the upload screen with a fragment picker.
4. Add current-site context, permissions, and offline handling.
