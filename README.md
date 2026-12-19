# Naseh (ناصح): Smart Personal Finance App

**Course:** Software Development for Mobile Applications · **Instructor:** Dr. Atef Mousa
**Team:** Ahmed Ali · Ibrahim Othman · Faculty of Artificial Intelligence, Kafrelsheikh University

Naseh ("advisor" in Arabic) is a Flutter app for managing personal money in Egypt. Ahmed built it and uses it every day. It covers:

- Wallets: banks, InstaPay, Vodafone Cash, cash and crypto.
- Daily spending.
- Money owed to you and money you owe, with a per-person statement.
- A purchase planner.
- Tasks.
- An AI advisor.

The UI is Arabic and English (RTL/LTR) with a dark theme.

For this course we added a **live Exchange Rates feature**. It covers the course topics that were missing:
- dio with a real API, plus loading, error, empty and retry states.
- Riverpod.
- A validated form.
- go_router data passing.

<p align="center">
  <img src="screenshots/01_rates.jpg" width="230">
  <img src="screenshots/02_detail_form.jpg" width="230">
  <img src="screenshots/03_validation.jpg" width="230">
</p>
<p align="center">
  <img src="screenshots/04_error_retry.jpg" width="230">
  <img src="screenshots/05_empty.jpg" width="230">
  <img src="screenshots/06_dashboard.jpg" width="230">
</p>
<p align="center"><img src="screenshots/07_desktop_responsive.jpg" width="700"></p>

## Download

**Live web version:** https://budget-ai-bfdaa.web.app (Firebase Hosting; the route guard opens `/login` first).

| APK | What it is |
|---|---|
| **[Naseh-demo.apk](../../releases/latest)** | Opens straight into the app with sample data and no login. **Use this one to try the app.** |
| **[Naseh-release.apk](../../releases/latest)** | The real app: Firebase login (the route guard sends you to `/login`), then your own data. |

## How each required topic is covered

| Requirement | Where |
|---|---|
| **go_router, 3–4+ screens** | `lib/main.dart`: `GoRouter` with 14 routes: login, register, dashboard, spending, debts, planner, tasks, AI advisor, settings, **rates**, **rates/:code**… |
| **Data passing between screens** | Tapping a currency calls `context.push('/rates/EGP', extra: RateDetailArgs(...))`. The detail route reads `state.pathParameters['code']` and `state.extra` (`lib/main.dart`, `lib/screens/rates_screen.dart`). Opened without `extra` (refresh or deep link), the detail screen looks the code up through Riverpod instead. |
| **Route guard with `redirect`** | Top-level `redirect` in `lib/main.dart`. Signed-out users are sent to `/login`, and signed-in users are kept out of the auth pages. While Firebase restores the session, the user waits on `/loading?from=…` and is then returned to the page they asked for. `refreshListenable` re-runs the guard on login and logout. |
| **Riverpod** | `lib/providers/rates_providers.dart`: `Provider` (the dio client), `AsyncNotifierProvider` (the base currency, persisted), and `FutureProvider` (the rates, which depend on the base). The screens use `ConsumerStatefulWidget` and `ConsumerWidget`. `ProviderScope` wraps the app in `lib/main.dart`. |
| **Validated form** | `ConverterForm` in `lib/screens/rate_detail_screen.dart`: `Form`, `GlobalKey<FormState>` and `TextFormField` with a `validator` that checks for an empty, non-numeric, ≤ 0 or too-large amount, plus `autovalidateMode` and input formatters. |
| **dio + real API** | `lib/services/rates_api.dart`: `Dio` with `BaseOptions`, timeouts, and the free [open.er-api.com](https://open.er-api.com) (`GET /v6/latest/{base}`, no key). |
| **fromJson models** | `lib/models/exchange_rates.dart`: `ExchangeRates.fromJson` and `RateEntry.fromJson`. The rest of the app also uses models with `fromMap` (`lib/models/models.dart`). |
| **Loading / error / empty states, clear messages, retry** | `lib/widgets/state_views.dart` has `LoadingView`, `ErrorView` (with a **Retry** button) and `EmptyView`. Each `DioExceptionType` maps to its own message (timeout, offline, server error, bad data, unsupported currency) in Arabic and English. Retry and the refresh button call `ref.invalidate(ratesProvider)`, and pull-to-refresh calls `ref.refresh`. |
| **State-management integration** | The rates come from `ratesProvider`. Changing the base currency through the notifier refetches them automatically because `ratesProvider` watches the base provider. |
| **shared_preferences** | The selected base currency (`BaseCurrencyNotifier`), the language, the menu order you set (`main_navigation.dart`), and the last good exchange rates kept as an offline fallback (`exchange_rate_service.dart`). |
| **ThemeData** | `MaterialApp.router(theme: ThemeData.dark().copyWith(...))` with Google Fonts (Readex Pro for Arabic, Manrope for Latin) and the brand colours in `lib/theme.dart`. |
| **Image.asset (registered assets)** | `assets/` and `assets/logos/` are registered in `pubspec.yaml`. `Image.asset('assets/naseh_avatar.png')` is used in `EmptyView`, and the bank and wallet logos come from `lib/utils/logo_helper.dart`. |
| **Responsive layout** | `LayoutBuilder` in the rates grid: 1 column on phones, up to 4 on wide screens. The detail screen is capped at 560 px and centred. The main shell uses a bottom bar on phones and a side menu on wide screens (`MediaQuery` in `main_navigation.dart`). |
| **Code quality** | Folders are `models / services / providers / screens / widgets / utils / l10n`. There are reusable widgets (`RateTile`, `LoadingView`, `ErrorView`, `EmptyView`). The code uses `const` constructors and `super.key`, every `TextEditingController` and `AnimationController` is disposed, and filenames are snake_case. |

### Why provider *and* Riverpod?

The course prefers Riverpod. Naseh was written before this course and already had more than 20 screens built on `provider`/`ChangeNotifier`: auth, Firestore streams, wallets, debts and tasks. Rewriting all of that a day before submission would risk breaking an app that is used every day. So:

- **New feature code uses Riverpod.** That is the exchange-rates feature: the API client, the persisted base currency, async loading, and invalidate for retry.
- **The existing modules stay on provider.** Both packages live side by side: `ProviderScope` wraps the `MultiProvider` in `main.dart`.
- **Plan:** migrate the remaining modules one at a time to `AsyncNotifier`/`StreamProvider`.

## Project structure

```
lib/
├── main.dart                  # Firebase init, ProviderScope + MultiProvider, GoRouter + redirect guard, ThemeData
├── demo/demo_main.dart        # Same screens with in-memory sample data (no login) – used for the demo APK
├── models/                    # models.dart (Wallet, Expense, Debt…), exchange_rates.dart (fromJson)
├── services/                  # rates_api.dart (dio), firestore_service, auth_service, export (PDF/Excel)…
├── providers/                 # rates_providers.dart (Riverpod), budget_provider / language_provider (provider)
├── screens/                   # rates_screen, rate_detail_screen, dashboard, expenses, debts, tasks, AI advisor…
├── widgets/                   # state_views.dart (loading/error/empty), dialogs, cards, charts
├── utils/                     # date helpers, logo helper, CSV export
└── l10n/app_translations.dart # Arabic + English strings (context.t('key'))
test/rates_test.dart           # fromJson, dio error mapping (fake adapter) and form validation tests
```

## Run it

```bash
flutter pub get
flutter run                                  # the real app (Firebase login)
flutter run -t lib/demo/demo_main.dart       # sample data, no login
flutter test                                 # unit + widget tests
flutter build apk --release                  # build/app/outputs/flutter-apk/app-release.apk
```

The AI advisor needs a Gemini key. The key is **not** in the repository. To use the advisor, copy `secrets.example.json` to `secrets.json`, put your key in it, and add `--dart-define-from-file=secrets.json` to the run or build command. Without a key, everything else works and the advisor shows an error message.

## Tech

Flutter 3.41 · Dart 3.11 · go_router · flutter_riverpod · provider · dio · shared_preferences · Firebase Auth & Cloud Firestore · fl_chart · pdf / excel export · Google Fonts
