# HazardRadar AI

> **Crowdsourced, AI-triaged urban hazard radar for commuters in Mandaue City, Cebu**
> *See the risk before you walk into it.*

**Status:** in active testing (Mobile Programming I project). The AI and routing proxy is hosted on
Cloudflare Workers; the app runs from a local build, and a local proxy is still available for development.
Last updated 4 Dec 2026; describes the app at commit `f573d32`.

![Flutter](https://img.shields.io/badge/Flutter-3.38-02569B.svg?logo=flutter)
![Dart](https://img.shields.io/badge/Dart-3.10-0175C2.svg?logo=dart)
![Firebase](https://img.shields.io/badge/Firebase-Spark%20plan-FFCA28.svg?logo=firebase&logoColor=black)
![Node.js](https://img.shields.io/badge/Node.js-22-339933.svg?logo=node.js&logoColor=white)
![Express](https://img.shields.io/badge/Express-5-000000.svg?logo=express)
![Cloudflare Workers](https://img.shields.io/badge/Proxy-Cloudflare%20Workers-F38020.svg?logo=cloudflare&logoColor=white)
![Groq](https://img.shields.io/badge/AI-GPT--OSS%20120B%20on%20Groq-F55036.svg)
![OpenStreetMap](https://img.shields.io/badge/Map-OpenStreetMap-7EBC6F.svg?logo=openstreetmap&logoColor=white)
![Platforms](https://img.shields.io/badge/Platforms-Android%20%7C%20Web-3DDC84.svg?logo=android&logoColor=white)

---

## Contents
1. [Executive Summary](#1-executive-summary)
2. [System Features](#2-system-features)
3. [System Architecture](#3-system-architecture)
4. [Tech stack](#4-tech-stack)
5. [Project layout](#5-project-layout)
6. [Requirements](#6-requirements)
7. [First-time setup](#7-first-time-setup)
8. [Running the app](#8-running-the-app)
9. [Testing](#9-testing)
10. [Configuration reference](#10-configuration-reference)
11. [Data model](#11-data-model)
12. [Levels, limits, and rules](#12-levels-limits-and-rules)
13. [Design system](#13-design-system)
14. [Troubleshooting](#14-troubleshooting)
15. [Known limitations](#15-known-limitations)
16. [Security notes](#16-security-notes)
17. [Documentation hub](#17-documentation-hub)

---

## 1. Executive Summary

Urban commuters in Cebu meet the same hazards every day: deep potholes, exposed or sparking wires,
broken streetlights, flash flooding, and fallen obstructions. Reporting them is slow and scattered:

* **Fragmented reporting channels:** complaints end up in social media posts and hotline queues
  that city crews cannot sort or track.
* **Vague descriptions:** notes are emotional, incomplete, or in mixed languages, so triage takes time.
* **No live awareness:** commuters cannot see the risks on their route before they reach them.
* **No ground truth:** there is no simple way to check that a report is real, still there, or fixed.

**HazardRadar AI** puts a live, color-coded hazard map in every commuter's pocket. A report is a GPS
fix, a photo, and a short note in English, Tagalog, or Cebuano. An AI model (OpenAI's open-weight
GPT-OSS 120B, served by Groq) turns the note into a standard category, a risk level, and a one-line summary. Neighbors within 200 m confirm or dispute
it, and city staff work through a prioritized dispatch queue until the hazard is resolved. Everything
runs on free tiers: Firebase Spark, Groq, Cloudflare Workers, and OpenStreetMap.

---

## 2. System Features

### Mobile and Web App (`lib/`, Flutter for Android and web)
* **Live Hazard Radar:** public Active and In-progress reports stream onto an OpenStreetMap map as
  round pins colored by risk (Low green, Medium amber, High red-orange, In progress blue). Nearby pins
  merge into rounded count blocks, colored by their highest risk, that zoom in when tapped. The camera stays inside the Philippines and
  falls back to Mandaue City when GPS is off, and follows your live GPS fix (shown as "GPS ±N m").
  Map tiles are cached on the phone (up to 150 MB). Rotation is locked, camera moves are animated, and
  pin clustering and tile loading are tuned so panning stays smooth. A **Recenter on me** button
  replaces the old zoom buttons; pinch or scroll to zoom.
* **Search That Moves the Map:** search by HZD id, category, risk ("high risk"), status
  ("in progress"), "verified", or any word of the AI summary, in any case or word order. One filter
  dropdown ("All 8") lists All, High risk and each category with live counts, sharing a row with
  **Ask Radar AI**. Both fly the camera to the matching pins. The search field has a clear button.
* **Proximity and New-Report Alerts:** a banner warns about a High-risk hazard within 100 m of you
  (once per hazard per session) and about new High-risk reports while you watch the map.
* **Hazard Sheet:** a short summary that expands to the photo (tap for full screen with pinch zoom),
  reporter note and trust level, recommended action, distance, and the community vote tally. A copy
  button copies the `HZD-…` reference.
* **Four-Step Report Wizard:** confirm the location (real GPS only; drag the lifting drop-pin up to
  100 m), take a photo with the camera **or choose one from the gallery** (compressed to 150 KB or
  less), write a note, then review the AI result before publishing. If the AI is unreachable, an
  on-device keyword classifier answers, and the app sends the note to the AI again on a later launch.
* **Radar AI Assistant:** a chat grounded in 20 hazards: the nearest to you plus the 5 newest reports anywhere, each with its HZD reference and the date and time it was reported. It has risk
  analysis, recommendations, a 3-question commuter interview, and safe-detour modes. It also knows the
  city-wide report statuses (active, in progress, resolved, quarantined) and the newest resolved or
  moderated reports with their crews, so it can answer "How many are in progress?" or "Which crew fixed
  HZD-…?". A "Report status" quick prompt asks exactly that. It corrects itself when told it is wrong,
  answers thanks and small talk briefly, and offers a **Send feedback** button for comments about the app.
  It names the newest verified, fixed (resolved), and fake (quarantined) reports from data rebuilt at every
  question, and posts **Live update** notes in the chat when a report is filed, verified, started by a crew,
  resolved, or hidden. Asking about a place ("hazards in Cebu City?") makes the app look the place up on
  OpenStreetMap's Nominatim (only the place name is sent), move the map there, and ask again about the hazards
  around it, with a **Show … on map** button. Only incident id, HZD reference, category, risk,
  status, verified flag, net votes, summary, and report time are sent; reporter ids and notes stay on the phone. Map actions are accepted only for
  incidents the app sent. Tapping a mode chip asks right away, a status indicator shows while the AI
  works, and each reply has a copy button.
* **Hazard-Avoiding Walking Route:** pick a destination within 10 km. The route keeps at least 30 m
  from High and Medium hazards when the streets allow it and detours around the hazard that blocks the
  way. The suggested safe route is drawn **green**. When the shortest way passes a hazard, it is drawn
  in semi-transparent **red** on top (so both stay visible), and a small key explains both. When no
  safer route exists, the route is red and the panel says so plainly. A destination marker shows where
  you are going, and the app suggests a safer route when a High or Medium hazard comes within 30 m of
  the one you are on. If the proxy is unreachable or refuses the request, the app asks the public OSRM
  router directly (it sends only coordinates) and picks the safest route on the phone.
* **Community Verification:** Google-linked users vote "Still here" or "Fixed or fake" within 200 m.
  The sheet shows the result right away in green: "Vote recorded.", "Verified…" at +3 net votes (the
  Verified badge appears), or, at -3, that the report is now hidden and sent to a moderator.
  Neighborhood Sentinels can flag spam and duplicates.
* **My Reports:** your own reports with time, status, and crew. Tap a card to open its hazard sheet,
  search by id, category, risk, AI summary, or city note, and page through the list (5 per page). Cards whose status changed
  since you last looked are highlighted.
* **Report Transparency:** in its own sub-tab of My Reports, next to My reports, every user sees city-wide reports the city
  resolved (with the crew and the city's note) and reports moderators took off the map (quarantined
  with the reason, restored, or removed as spam), with Resolved and Quarantined counts, search, and a
  marker on new entries. A resolved entry shows "Reported by [name]" only if that reporter turned the
  credit on in Settings.
* **Update Badges:** count badges on the bottom tabs say what changed since you last looked: new
  hazards on Radar, status updates and new transparency entries on My Reports (each sub-tab shows its own count), account reminders on Settings and the avatar, and,
  for staff, open tickets and moderation work on Dispatch.
* **Civic Trust Points and Levels:** 10 points per report and 10 more when the city resolves it.
  Levels unlock higher daily limits, heavier votes, and moderation tools.
* **Agreements:** after Google sign-in, the app asks you to accept the Privacy Policy, Terms of Use,
  and Community Guidelines before you continue. The dialog cannot be dismissed until all three are
  ticked. Acceptance is saved on the account in Firestore, so it is asked only once on any device.
* **Profiles:** next, the app asks for your name. Your name and a round profile photo (or initials)
  show in the top bar (avatar only) and the account sheet, and you can change both.
* **Settings:** grouped cards with level details (points, progress, what your level can do), today's
  report allowance, account status, a Light/Dark toggle (Light by default, saved on the device), a
  data saver that loads photos only on tap, and, for accounts, **Show my name on my resolved reports**
  (off by default). Sheets for the Privacy Policy, Terms of Use, Community Guidelines, About, and
  Feedback are one tap away.
* **Clear Feedback:** success messages are green with a check icon; errors and blocked actions are
  red with a warning icon, in both light and dark mode. Messages can be dismissed.

### City Staff Console (Dispatch tab, in the same app)
* **Dispatch Queue (dispatchers and admins):** open tickets ordered High first and oldest first, with
  KPIs, a search box, and risk and status filter chips with counts. A banner warns about urgent
  High-risk tickets. Start work with a crew, resolve with a note (credits the reporter), edit the
  crew, or override the AI rating; quick-pick chips fill in common crews and notes. Status moves one
  way: Active, In progress, Resolved. Each ticket shows "Reported by [name] · [level]", which opens
  that user's page (read-only for dispatchers).
* **Quarantine Review (dispatchers and admins):** disputed and flagged reports with their reporter,
  a photo preview, and risk and category badges; restore, or (admins only) purge permanently. Admins
  also get **Sync transparency log**, which adds reports resolved or quarantined before the public
  log existed.
* **Tab Counts:** the Dispatch tab and its Queue and Quarantine sub-tabs show live count pills for
  work waiting. Users and Analytics carry no tab badge.
* **User Management (admins):** a list of names and roles with role and account-status filter chips;
  Warned, Suspended, and Banned users carry a coloured badge. Each user's page shows stats, a report
  history (quarantined now, removed as spam), and a suggested action from the moderation guideline
  (see [docs/STAFF_SETUP.md](docs/STAFF_SETUP.md)). The suggestion is a hint only; the admin changes
  role and level, account status (Warned, Suspended until a date, Banned), and the emergency
  no-daily-limit switch. Admins cannot change their own account.
* **City Analytics (admins):** resolution rate, mean time to resolve, active counts by risk, category
  share, 1 km hotspot cells, how many reports the AI classified, and the photo storage meter against the free 1 GiB.
* **Staff Sign-In:** city-issued email and password accounts, or Google accounts with a staff role.
  A Google admin can add a staff password so the email form also works with their Gmail. Password
  fields have a show/hide toggle.

### AI and Routing Proxy (`proxy/`, Cloudflare Workers or Node.js and Express)
* **Two Hosts, Same Behavior:** `src/worker.js` runs the proxy on **Cloudflare Workers** (the hosted
  deployment). `src/server.js` runs the same endpoints with Express on your PC for development.
* **Key Isolation:** the only component that holds the Groq API key. The app never sees it. On
  Workers the key is a Worker secret, never a value in `wrangler.toml`.
* **AI Model:** OpenAI's open-weight **GPT-OSS 120B** (`openai/gpt-oss-120b`) through the Groq API,
  configurable with `GROQ_MODEL`.
* **Per-User Authentication:** every request carries the user's Firebase ID token, verified against
  Google's public keys. If the token has expired, the app refreshes it and retries once. Requests are
  rate-limited per user (30 per minute; 6 routes per minute).
* **Browser Origins:** the hosted proxy accepts browser requests only from the origins listed in
  `ALLOWED_ORIGINS` (plus localhost for development).
* **Endpoints:** `/triage` (category, risk, summary, action in strict JSON), `/chat` (Radar AI), and
  `/detour` (OSRM walking routes, then the safest pick). `/health` answers without a token.
* **Privacy:** request bodies and headers are never logged; only method, path, status, and duration.

### Firebase Backend (`firestore.rules`)
* **Rules as the Referee:** the Spark plan has no Cloud Functions, so the security rules enforce daily
  limits, points, level-ups, one vote per person, staff actions, account status, and photo sizes. The
  app repeats some checks only to show clear messages early.
* **Anonymous-First Accounts:** every install starts as a guest. Linking Google keeps the guest's data.
* **Photos in Firestore:** report photos (150 KB or less) and profile photos (29 KB or less) are Base64
  JPEG documents, so no paid Storage bucket is needed.
* **Public Transparency Log:** `transparency/{incidentId}` holds only safe fields (category, risk, what
  happened, reason, crew, city note, date, and the reporter's name only on resolved entries they opted
  in to). Each entry is written in the same transaction as the vote, flag, resolve, restore, or purge,
  and the rules check that it matches the report.
* **Tested Rules:** 100 emulator tests check allowed and denied cases for the rules.

---

## 3. System Architecture

```mermaid
flowchart TD
    subgraph Client["Flutter App (Android and Web)"]
        Radar["Radar map, search, alerts"]
        Wizard["Report wizard"]
        Chat["Radar AI chat"]
        Route["Safe walking route"]
        Staff["Dispatch console"]
    end

    subgraph Firebase["Firebase (Spark plan)"]
        Auth["Auth\nanonymous, Google, staff email"]
        Store[("Cloud Firestore\nincidents, votes, photos,\nusers, avatars, transparency")]
        Rules["firestore.rules\nlimits, points, roles"]
        Rules --- Store
    end

    subgraph Proxy["Proxy (Cloudflare Worker; Express locally)"]
        Token["ID token check\nand per-user rate limit"]
        Triage["/triage"]
        Ask["/chat"]
        Detour["/detour"]
        Token --> Triage & Ask & Detour
    end

    Groq["Groq API\nGPT-OSS 120B (configurable)"]
    OSRM["OSRM walking router"]
    OSM["OpenStreetMap tiles"]

    Client <-->|"live snapshots and writes"| Store
    Client -->|"sign-in"| Auth
    Wizard & Chat & Route -->|"Firebase ID token"| Token
    Triage & Ask --> Groq
    Detour --> OSRM
    Route -.->|"fallback when the proxy is unreachable"| OSRM
    Radar --> OSM
```

---

## 4. Tech stack

| Part | Technology |
|---|---|
| App | Flutter 3.38 (Dart 3.10), Material 3 with a custom rounded, flat theme |
| Map | `flutter_map` with OpenStreetMap tiles, `latlong2`, `geolocator` |
| Auth | `firebase_auth`, `google_sign_in` |
| Database | `cloud_firestore` |
| Photos | `image_picker`, `flutter_image_compress` |
| Settings | `shared_preferences` |
| Proxy (hosted) | Cloudflare Workers, deployed with Wrangler |
| Proxy (local) | Node.js 22, Express 5, `jose` (ID token checks), `dotenv` |
| AI | GPT-OSS 120B (`openai/gpt-oss-120b`) on the Groq API |
| Routing | OSRM foot profile (public FOSSGIS server by default; the app falls back to it directly) |
| Rules tests | `@firebase/rules-unit-testing` with the Firestore emulator (Java needed) |

---

## 5. Project layout

```text
hazardradarai/
├── lib/
│   ├── main.dart                 <-- Wires every service into HomeServices and starts the app
│   ├── config/                   <-- Dart-define values (proxy URL, Google client id)
│   ├── geo/                      <-- Geohash, Philippine bounds, Philippine day (UTC+8)
│   ├── models/                   <-- Incident, UserProfile, Report, TriageResult, Chat, HazardCategory
│   ├── services/                 <-- Firebase, proxy, location, photo, avatar, and policy code behind interfaces
│   ├── theme/
│   │   └── app_theme.dart        <-- Fixed colors (AppColors), light/dark palette (AppPalette), themes
│   └── ui/
│       ├── account/              <-- Account sheet, agreements (consent) dialog, name and photo dialogs
│       ├── chat/                 <-- Radar AI sheet and controller
│       ├── common/               <-- Feedback messages, logo, avatar, count badges, pagination, status pills
│       ├── dispatch/             <-- Queue, quarantine, users, user page, analytics
│       ├── home/                 <-- HomeScreen (tabs, top bar, profile handling)
│       ├── map/                  <-- Radar map, overlays, clusters, hazard sheet, alerts
│       ├── report/
│       │   └── wizard/           <-- The 4-step report wizard
│       ├── reports/              <-- My Reports
│       ├── settings/             <-- Settings, policy and About sheets, and the City staff section
│       └── splash/               <-- Launch screen
├── test/                         <-- Flutter unit and widget tests (fakes for every service)
├── proxy/                        <-- AI and routing proxy
│   ├── wrangler.toml             <-- Cloudflare Worker settings (no secrets)
│   ├── src/                      <-- worker (Cloudflare), server and app (Express), triage, chat, detour, idToken, rateLimit, config
│   └── test/                     <-- Proxy tests
├── rules-test/                   <-- Firestore rules tests against the emulator
├── docs/                         <-- Walkthrough, explanations, staff setup
├── assets/                       <-- Fonts (DM Serif Display) and the splash image
├── tool/                         <-- Launcher icon generator (flutter test tool/launcher_icons_test.dart)
├── android/                      <-- Android project
├── web/                          <-- Web project
├── firestore.rules               <-- Security rules (publish in the Firebase console)
├── firestore.indexes.json        <-- The composite indexes the app needs (record only; create in the console)
├── firebase.json                 <-- Emulator settings for the rules tests
├── .env.example                  <-- Proxy settings template (copy to .env)
├── dart_defines.example.json     <-- App build values template (copy to dart_defines.json)
├── pubspec.yaml                  <-- Flutter dependencies and fonts
└── README.md                     <-- This file
```

---

## 6. Requirements

- Flutter 3.38 or newer (stable channel), with Android SDK and Chrome for web.
- Node.js 20 or newer (tested on 22) for the proxy and the rules tests.
- Java 11 or newer (tested on 23) for the Firestore emulator in `rules-test`.
- A Firebase project of your own. Set `FIREBASE_PROJECT_ID` in `.env` to its project id.
- A Groq API key.
- A Cloudflare account, to host the proxy as a Worker (optional for local development).
- An Android phone with USB debugging, or an emulator.

---

## 7. First-time setup

Run every command from the project folder (the one with `pubspec.yaml`), in PowerShell. `adb` is in
your Android SDK's `platform-tools` folder. Add that folder to `PATH`, or type the full path to `adb.exe`.

### 7.1 Firebase console
1. **Authentication > Sign-in method:** enable **Anonymous** and **Google**. Enable **Email/Password**
   only if you want email staff accounts or the "Set staff password" option.
2. **Android Google sign-in:** add your debug SHA-1 to the Android app in **Project settings**. Get it
   with `cd android; .\gradlew signingReport`.
3. **Firestore Database:** create the database, then open **Rules**, paste the whole of
   `firestore.rules`, and click **Publish**. Republish after every change to that file.
4. **Firestore Database > Indexes > Composite > Create index > Create structured index**, collection
   `incidents`, query scope **Collection**. Create both:
   - `visibility` Ascending, `status` Ascending, `createdAt` Descending (the Radar map)
   - `reporterUid` Ascending, `createdAt` Descending (My Reports)

   Wait until both show **Enabled**. They are also written in `firestore.indexes.json`.
5. **First admin:** sign in to the app once with Google, then in **Firestore Database > Data > users**
   open the document whose id is your **User UID** (from **Authentication > Users**) and set
   `role` = `ADMIN` (string) and `tier` = `5` (number). After that, admins manage roles in the app.
   Details: [`docs/STAFF_SETUP.md`](docs/STAFF_SETUP.md).

### 7.2 Local proxy (development)
1. `Copy-Item .env.example .env`
2. Open `.env` and set `GROQ_API_KEY` and `FIREBASE_PROJECT_ID` (your Firebase project id).
3. `cd proxy; npm install`

### 7.3 App build values
1. `Copy-Item dart_defines.example.json dart_defines.json`
2. Set `PROXY_URL` to your Worker URL (`https://<your-worker>.workers.dev/`), or to
   `http://127.0.0.1:3000/` for the local proxy (works for web and for a USB phone with `adb reverse`).
   Set `GOOGLE_SERVER_CLIENT_ID` to the **Web client** OAuth id from the Firebase / Google Cloud console.
3. `flutter pub get`

`.env` and `dart_defines.json` are git-ignored. Never commit them.

### 7.4 Hosted proxy (Cloudflare Workers)
Run these from `proxy/`. Wrangler asks you to sign in to Cloudflare the first time.
1. In `wrangler.toml`, set `FIREBASE_PROJECT_ID` to your project id and `ALLOWED_ORIGINS` to the
   web origins allowed to call the proxy (comma-separated; localhost is always allowed). Only
   non-secret values belong in this file.
2. Store the Groq key as a Worker secret, never in `wrangler.toml`: `npx wrangler secret put GROQ_API_KEY`
   (optional settings such as `GROQ_MODEL` can be added the same way or as `[vars]`).
3. Deploy: `npx wrangler deploy`. Wrangler prints the Worker URL; put it in `PROXY_URL`.
4. Check it: `https://<your-worker>.workers.dev/health` should answer `{"status":"ok"}`.

Redeploy after every change in `proxy/src/`. `.wrangler/` is git-ignored.

---

## 8. Running the app

**With the hosted proxy** (`PROXY_URL` is your Worker URL), nothing else needs to run:
- Phone: `flutter run --dart-define-from-file=dart_defines.json`
- Web: `flutter run -d chrome --dart-define-from-file=dart_defines.json`

**With the local proxy** (`PROXY_URL` is `http://127.0.0.1:3000/`), use separate terminals:

1. **Proxy:** `cd proxy; npm start`
   - Check it: open `http://127.0.0.1:3000/health`, which should answer `{"status":"ok"}`.
2. **Phone over USB:**
   - `adb reverse tcp:3000 tcp:3000`
   - `flutter run --dart-define-from-file=dart_defines.json`
3. **Web:** `flutter run -d chrome --dart-define-from-file=dart_defines.json`

While running:
- `r` hot reload, `R` hot restart (use `R` after bigger changes), `q` quit.
- Changing `dart_defines.json` needs a full restart (`q`, then `flutter run` again).
- Restart the local proxy (`Ctrl+C`, `npm start`) after proxy changes or `.env` changes; redeploy the
  Worker (`npx wrangler deploy`) for the hosted one.
- Run `adb reverse` again whenever the phone reconnects. `adb reverse --list` must show `tcp:3000 tcp:3000`.

Build a web release with `flutter build web --dart-define-from-file=dart_defines.json` (output in `build/web`).

---

## 9. Testing

| What | Command | Count at `f573d32` |
|---|---|---|
| Static analysis | `flutter analyze` | 0 issues |
| Flutter tests | `flutter test --no-pub` | 263 |
| Proxy tests (Express and Worker) | `cd proxy; npm test` | 62 |
| Firestore rules tests | `cd rules-test; npm install; npm run emulator:test` | 100 |

- The rules tests start a local Firestore emulator on port 8085 (project `demo-hazardradar`) and never
  touch the real database.
- Lines mentioning `osm-warn` in the Flutter test output are a reminder from the map library about the
  public tile server, not failures.
- PowerShell may show exit code 1 when Flutter writes to stderr, even when everything passed. Read the
  last lines ("All tests passed!", "No issues found!").

Manual test path: [`docs/WALKTHROUGH.md`](docs/WALKTHROUGH.md).

---

## 10. Configuration reference

### App (`dart_defines.json`, passed with `--dart-define-from-file`)
| Key | Purpose | Without it |
|---|---|---|
| `PROXY_URL` | Base URL of the proxy (your Worker URL, or the local proxy) | Ask Radar AI is hidden; triage is offline only; Safe route asks the public OSRM router directly |
| `GOOGLE_SERVER_CLIENT_ID` | Web OAuth client id for Google sign-in on Android | Android reads it from `google-services.json` |

### Proxy (`.env` in the repo root for the local proxy; Worker secrets and `wrangler.toml` `[vars]` for the hosted one)
| Key | Default | Purpose |
|---|---|---|
| `GROQ_API_KEY` | (required) | Groq API key. On Workers, set it only with `npx wrangler secret put` |
| `FIREBASE_PROJECT_ID` | value in `.env.example` | Project whose ID tokens are accepted |
| `GROQ_MODEL` | `openai/gpt-oss-120b` | Groq model |
| `GROQ_TIMEOUT_MS` | `8000` | Groq request timeout |
| `RATE_LIMIT_PER_MINUTE` | `30` | Requests per user per minute |
| `DETOUR_PER_MINUTE` | `6` | Route requests per user per minute |
| `OSRM_BASE_URL` | `https://routing.openstreetmap.de/routed-foot` | Walking router |
| `PORT` | `3000` | Local proxy port (not used on Workers) |
| `ALLOWED_ORIGINS` | none (localhost only) | Workers only: comma-separated web origins allowed by CORS; `*` wildcards allowed for subdomains |

---

## 11. Data model

| Path | Contents |
|---|---|
| `users/{uid}` | `role` (CITIZEN, VERIFIER, DISPATCHER, ADMIN), `tier` (1 to 5), `accountStatus`, `suspendedUntil`, `rateLimitOverride`, `reportDay`, `reportCount`, `ctp` (trust points), `reportsTotal`, `reportsResolved`, `reportsRemoved` (removed as spam), `displayName`, `creditName` (opt-in public credit), `focusBadge` |
| `avatars/{uid}` | `imageBase64` (29 KB JPEG or less), `updatedAt` |
| `incidents/{id}` | `reporterUid`, `reporterTier`, `category`, `riskLevel`, `aiSummary`, `recommendedAction`, `aiProcessed`, `note`, `latitude`, `longitude`, `geohash`, `photoBytes`, `status` (ACTIVE, IN_PROGRESS, RESOLVED), `visibility` (PUBLIC, QUARANTINED), `netVotes`, `assignedCrew`, `resolutionNote`, timestamps |
| `incidents/{id}/photo/main` | `imageBase64` (150 KB JPEG or less), `mimeType`, `reporterUid` |
| `incidents/{id}/votes/{uid}` | `value` (plus or minus 1 or 2), `createdAt` |
| `transparency/{incidentId}` | public log entry: `category`, `riskLevel`, `kind` (RESOLVED, QUARANTINED, RESTORED, PURGED), `reason` (COMMUNITY_VOTES, SENTINEL_FLAG), `crew`, `resolutionNote`, `at`, and `reporterName` only on RESOLVED entries whose reporter opted in. Readable by every signed-in user; never holds the uid, note, or photo |

Categories: Pothole, Electrical, Flooding, Obstruction, Lighting, Other. Reports are shown with a short
reference such as `HZD-4F9A2C` (the first 6 characters of the document id).

---

## 12. Levels, limits, and rules

| Level | Title | How you get it | Reports per day | Vote weight | Extras |
|---|---|---|---|---|---|
| 1 | Commuter Observer | Default (guest) | 3 | none | Browse, report, chat |
| 2 | Civic Scout | Google sign-in or 50 points | 10 | 1 | Voting within 200 m |
| 3 | Neighborhood Sentinel | 250 points and 85% of reports resolved | unlimited | 2 | Flag spam, focus badge |
| 4 | Municipal Dispatcher | Set by an admin | unlimited | 2 | Queue, quarantine |
| 5 | System Administrator | Set by an admin | unlimited | 2 | Users, analytics, purge |

- **Points:** +10 for each published report, +10 when staff resolve it.
- **Day boundary:** midnight in the Philippines (UTC+8). Admins can switch off a user's daily limit.
- **Votes:** one per user per report, not on your own report. +3 net marks it verified, -3 net moves it
  to quarantine.
- **Account status:** Warned users see a banner but can still act. Suspended (until a date) and Banned
  users cannot report or vote.
- **Location:** reports need a real GPS fix inside the Philippines (latitude 4.5 to 21.3, longitude
  116.7 to 127.0). The fallback map center is never used for a report.

---

## 13. Design system

A clean, flat look with rounded geometry: rounded corners (10, 14, and 20 px; 24 px on the top of
bottom sheets), thin crisp outlines, and smooth transitions, with no shadows, elevation, or gradients.
Status and risk labels are borderless soft-tinted pills. Headings use DM Serif Display. The brand
logo has light and dark versions.

| Token | Light | Dark | Use |
|---|---|---|---|
| Background (`paper`) | Off-white `#F3F7FA` | Navy `#0F131E` | Screens, sheets, dialogs |
| Text (`ink`) | Navy ink `#111925` | Off-white `#F3F7FA` | Text, lines, icons |
| Panel (`sage`) | Sage `#D5E1E0` | `#1D2836` | Panels, chips, indicators |
| Primary | Navy `#111925` with off-white text | Off-white with navy text | Main buttons |
| High / Error | `#E73213` with black text | same | High risk, errors |
| Medium | `#C77700` | same | Medium risk |
| Low | `#2F7A56` | same | Low risk |
| In progress | `#2E4A62` with off-white text | same | Tickets a crew is working on |
| Success | `#256446` with off-white text | same | Success messages |

Use `context.palette` for colors that change with the mode, and `AppColors` for fixed colors.
The map tiles keep an off-white tint at 55% color in both modes.

---

## 14. Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Red "Could not load hazards" with `failed-precondition` | Missing composite index | Create the indexes in [7.1](#71-firebase-console) step 4 |
| Phone shows only your own reports, web shows everyone's | Same missing index (the phone shows its local cache) | Same as above |
| "The report was refused…" | Rules not published, daily limit reached, or account restricted | Publish `firestore.rules`; check the profile in the console |
| Phone: "Radar AI is not reachable", web works (local proxy) | `adb reverse` link dropped | Run `adb reverse tcp:3000 tcp:3000` again |
| Both phone and web can't reach Radar AI | Proxy not running or not deployed, or bad `GROQ_API_KEY` | Local: `npm start` in `proxy/`. Hosted: `npx wrangler deploy`, check the secret is set. Then check `/health` and the proxy log (`npx wrangler tail` for the Worker) |
| Web app: Radar AI or routes fail with a CORS error in the browser console (hosted proxy) | The web app's origin is not in `ALLOWED_ORIGINS` | Add the origin in `wrangler.toml`, then `npx wrangler deploy` |
| Ask Radar AI button missing | No valid `PROXY_URL` | Fix `dart_defines.json`, then a full restart |
| Safe route works but ignores some hazards or feels slower | The proxy was unreachable, so the app used the public OSRM router directly | Check the proxy as above; the direct route is a fallback only |
| The agreements dialog shows again on every sign-in | `firestore.rules` without the `legalAcceptedAt` rule are deployed, so the acceptance is saved only on the device | Deploy the rules: `firebase deploy --only firestore:rules` |
| Turning the "Show my name" switch fails for already-resolved reports | Rules from 23 Nov (reporter name credit sync) not published | Republish `firestore.rules` |
| "Could not save the photo" | Rules with `avatars/{uid}` not published | Republish `firestore.rules` |
| Voting, flagging, resolving, restoring, or purging fails with "Could not…" | Rules with `transparency/{incidentId}` not published (since 21 Nov) | Republish `firestore.rules` |
| Radar AI can't answer how many are resolved or quarantined | Proxy running old code, or the log is empty | Restart or redeploy the proxy; admins run **Sync transparency log** once |
| Purging a report or the "Show my name" switch fails after the 22 Nov update | Rules with `reportsRemoved` and `creditName` not published | Republish `firestore.rules` |
| Safe route still shows a single line instead of green and red | Proxy running old code | Restart or redeploy the proxy |
| Staff email form rejects your Gmail | Google accounts have no password | Settings > City staff > Set staff password (needs Email/Password enabled) |
| No Dispatch tab for an admin | `role` isn't exactly `ADMIN`, or you are on a different account | Fix the profile document, then switch tabs to reload |
| Old buttons or texts still show | App still running the old code | Press `R` (hot restart), or `q` and `flutter run` again |
| VS Code shows errors in `lib/main.dart` but `flutter analyze` is clean | Stale editor tab | Ctrl+Shift+P > Revert File (don't save), then Dart: Restart Analysis Server |

More cases, with the reason behind each: [`docs/WALKTHROUGH_WHY.md`](docs/WALKTHROUGH_WHY.md), sections 13 to 15.

---

## 15. Known limitations

- **Development-only services.** The public OpenStreetMap tile server and the public OSRM router are
  for demos. A release needs a hosted tile provider and routing service.
- **Proxy hosting limits.** On the Cloudflare Workers free plan, the hosted proxy has a daily request
  limit. Heavy use would need a paid plan.
- **Routing fallback.** When the proxy cannot be reached, the app asks the public OSRM router
  directly, which is slower and meant for demos.
- **Search and filters cover only loaded pins** (the newest 150 public open reports).
- **Analytics uses the newest 500 reports.**
- **Storage:** everything, including photos, shares the free 1 GiB of Firestore storage. The
  Analytics screen shows an estimate.
- **The map stays light in dark mode.** Only the panels around it change.
- **Users without a saved name** show as "Name not set yet" to admins until they open the app and save one.
- **Open design questions:**
  - The Quarantine button says "Restore and verify" but resets votes to 0.
  - Staff vote with weight 2 and see the focus badge picker.
- **Android package id** is still `com.example.hazardradarai`.

---

## 16. Security notes

- Never commit `.env` or `dart_defines.json`. Before committing, scan the staged diff:
  `git diff --cached | Select-String -Pattern 'AIza|gsk_[A-Za-z0-9]{20,}|PRIVATE KEY' -CaseSensitive:$false`
- On Cloudflare, the Groq key is a Worker secret (`npx wrangler secret put GROQ_API_KEY`). Never put
  it in `wrangler.toml`, which is committed. `.wrangler/` is git-ignored.
- Keep documentation free of secrets and private values: use placeholders such as
  `<your-worker>.workers.dev` instead of real URLs, keys, OAuth client ids, user ids, or emails.
- `google-services.json` and `lib/firebase_options.dart` contain public Firebase identifiers and are
  tracked on purpose. Protect the project with the rules and, optionally, by restricting the Android
  API key to the app's package name and SHA-1.
- Every proxy request needs a valid Firebase ID token and is rate-limited per user. Request bodies and
  headers are never logged. The hosted proxy accepts browser calls only from `ALLOWED_ORIGINS`.
- The direct OSRM fallback sends only route coordinates (no tokens, user ids, or notes).
- The chat sends only incident id, category, risk, and summary to the AI. Reporter ids and notes stay
  on the phone.
- The app shows names and emails, never raw user ids.

---

## 17. Documentation hub

| File | What it covers |
|---|---|
| [`docs/WALKTHROUGH.md`](docs/WALKTHROUGH.md) | Step-by-step manual test path through every screen (58 numbered steps, plus lettered sub-steps for newer features) |
| [`docs/WALKTHROUGH_WHY.md`](docs/WALKTHROUGH_WHY.md) | Why each screen, action, and message behaves as it does, plus a change log |
| [`docs/STAFF_SETUP.md`](docs/STAFF_SETUP.md) | Creating staff accounts, giving roles, working in Dispatch, and the moderation guideline |
| [`docs/PLAN_TRANSPARENCY_AND_ROUTES.md`](docs/PLAN_TRANSPARENCY_AND_ROUTES.md) | Finished plan (21 Nov): vote outcomes, transparency log, status-aware Radar AI, colored routes |
| [`docs/PLAN_MODERATION_SIGNALS.md`](docs/PLAN_MODERATION_SIGNALS.md) | Finished plan (21 Nov): reporter line for staff, moderation suggestions, opt-in reporter credit |
| [`rules-test/README.md`](rules-test/README.md) | Running the Firestore rules tests |
| `firestore.rules` | The comments above each rule explain what it allows |
