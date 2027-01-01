# BashaHishab Mobile

[![Download Android APK](https://img.shields.io/badge/Download-Android%20APK-087E78?style=for-the-badge&logo=android&logoColor=white)](https://github.com/mdmahedihassanshuvo/BashaHishab-Mobile/releases/download/android-preview/BashaHishab.apk)

**Android preview download.** The release link above points to the latest successful Android preview build. Sign in to GitHub with access to this private repository, download the APK on Android, open it, and allow installation from that source if prompted. This is a debug-signed preview, not a Play Store release. If Android reports a signing mismatch when upgrading, uninstall the previous preview before installing the new APK; your cloud account data remains on the server.

Native Flutter/Dart companion to [BashaHishab](https://github.com/mdmahedihassanshuvo/BashaHishab). The original React/Django repo is unchanged. The app shares the existing cloud database through the Django REST API, not a new backend or a WebView.

## Features and role matrix

| Capability | Super Admin | Manager | Resident |
|---|:---:|:---:|:---:|
| Sign in, registration, password reset, change password, sign out | ✓ | ✓ | ✓ |
| Dashboard, profile, theme | ✓ | ✓ | ✓ |
| House setup and room setup | ✓ | ✓ (one house) | — |
| Resident list/create/update and make inactive via leave date | ✓ | ✓ (own house) | Own profile |
| Deposits and expenses (add, edit, delete), categories and food item breakdown | — | ✓ | Own deposits (read-only) |
| Daily bulk meals, edit/delete, monthly filters and meal rate | — | ✓ | Own meals (read-only) |
| Monthly meal sheet and resident statements, Android/iOS print or Save PDF | — | ✓ | Own report |
| Monthly balances, category expenses, recent activity and six-month financial trend | Overview | ✓ | Own monthly balance |

The admin's finance tools are not exposed in the app because the current **web UI** does not permit admin access to finance screens. The backend remains the authority for role and object-level permission checks. New accounts are created with the backend's default role; they are not automatically granted manager access.

## Architecture
```
lib/
  main.dart                       App bootstrap, session restore, theme
  core/
    api_client.dart                HTTPS, CSRF, cookies, JWT and session refresh
    formatters.dart                date/month, number and JSON utilities
  models/account.dart              role + first-login contract
  services/
    auth_service.dart              registration, password, secure session storage
    household_service.dart         house/room/resident and financial API operations
    report_service.dart            meal & statement tables, PDF and printing
  features/
    auth/                          login, signup, OTP, required password change
    home/                          role-aware navigation & manager/admin dashboard
    management/                    house, room and resident management
    finance/                       deposits, itemized expenses, bulk meals, statements
    resident/                      self-only dashboard, profile, ledger and reports
  widgets/                         reusable async UI, editor, metrics and date controls
test/                              Flutter contract and widget tests
tool/integration_check.dart        disposable real-Django integration smoke test
android/                           Flutter Android runner
ios/                               Flutter iOS runner
```

## Setup

Install a stable Flutter SDK (3.50.4 used for verification), Android SDK and Android Studio. On macOS, install Xcode for iOS.

```bash
flutter pub get
flutter analyze
flutter test
flutter run
flutter build apk --release
```

The app defaults to `https://bashahishab-backend.vercel.app`. To target a development API:

```bash
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000
```

Use localhost only for a disposable local test. Never place production credentials or server secrets in mobile source.

## API contract

| Endpoint | Methods | Use |
| --- | --- | --- |
| /api/auth/csrf/ | GET | Secure cookie CSRF token |
| /api/auth/login/ | POST | Phone + password; JWT access and refresh cookie |
| /api/auth/register/ | POST | Account registration |
| /api/auth/refresh/ | POST | Restore / renew JWT |
| /api/auth/logout/ | POST | Revoke refresh session |
| /api/auth/password/change/ | POST | First login or voluntary change |
| /api/auth/password/reset/ | POST | Request email OTP |
| /api/auth/password/reset/confirm/ | POST | Validate OTP and set password |
| /api/houses/ | GET, POST | List and add houses |
| /api/rooms/ | GET, POST | List and add rooms |
| /api/residents/ | GET, POST | List/create residents |
| /api/residents/{id}/ | PATCH | Update resident |
| /api/deposits/ | GET, POST | Deposit ledger |
| /api/expenses/ | GET, POST | Expenses, nested food items |
| /api/meals/ | GET, POST | Daily meal records |
| /api/{deposits,expenses,meals}/{id}/ | PATCH, DELETE | Edit/remove ledger record |
| /api/meals/bulk/ | POST | Batch create/update for a date |
| /api/meals/summary/ | GET | Manager month/house summary |
| /api/residents/me/statement/ | GET | Resident personal statement |

All financial totals, prorated rent/utilities, meal costs and balance allocations use the backend response. The mobile client does not substitute an independent financial calculation. Deposit month filtering is done locally because that endpoint returns all own/house deposits.

## Security and deployment

- Access tokens are memory-only. When **Remember me** is checked on sign-in, the refresh value is stored in OS secure storage and restored while valid; otherwise the session stays in memory only. Passwords are not saved by the app. Signing out clears the saved and in-memory session even if offline; the app reports if server-side token revocation could not be confirmed.
- CSRF bootstrap + header/cookie with login, refresh, logout; bearer authorization on protected resources.
- HTTPS and certificate validation in production; restricted local HTTP for development.
- Only use authenticated accounts for production. Tests create fixture records on a disposable SQLite copy, not the live household.
- Actual email delivery and resident account provisioning require the existing backend settings to be configured; the app uses existing endpoints and surfaces their errors.
- Android release signing and iOS signing are owned by the repository owner. Never commit signing credentials.

## Bengali PDF reports

The Android report builder uses the bundled Noto Sans Bengali font (SIL Open Font License) and Flutter text shaping for Bengali-containing strings, including conjuncts, Bengali numerals, and mixed Bengali/Latin resident names. Bengali text is embedded as print-resolution image cells to avoid malformed glyphs in the PDF engine. Other cells remain selectable text; shaped Bengali cells are visual rather than searchable/selectable. Wide meal sheets repeat the date column across column groups. See the font license in `assets/fonts/OFL.txt`.

## Maintenance

Update each feature under `lib/features/`, share common widgets, and add API regression tests when the server contract changes. Keep the original web repository separate.

## Verification and Android preview

- Original Django backend checked against an isolated SQLite database: 35 automated tests passed.
- Native Dart client connected to that same Django API: 21 integration checks passed for three role tiers, CSRF/cookie/JWT lifecycle, first-login password, resident isolation, ledgers and exact monthly calculation.
- Android preview workflow runs source analysis and Flutter tests before producing a debug-signed APK under GitHub Actions artifacts. The APK is for testing, not Play Store release.


