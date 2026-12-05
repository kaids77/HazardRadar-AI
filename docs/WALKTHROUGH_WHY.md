# HazardRadar AI: why every screen, action, and scenario behaves the way it does

Written from the source code in `lib/`, `firestore.rules`, and `proxy/`. Last updated 4 Dec 2026, after commit `f573d32`.
Each entry has three parts: **What you see**, **Why it happens** (the mechanism, with the file that does it), and **If it looks broken** (the usual cause). Use the last part when you report a bug.

Section 17 lists what changed from 20 Nov to 4 Dec, newest last. Read it first if you tested an older build.

Contents
1. Before you start: the moving parts
2. Launch: splash, sign-in, profile
3. The app frame: top bar, bottom tabs, Report button
4. Radar tab (map)
5. Hazard sheet (tap a pin)
6. Report wizard (4 steps)
7. Ask Radar AI (chat)
8. Safe walking route
9. My Reports tab
10. Settings tab
11. Account sheet (Google upgrade)
12. Dispatch tab (staff only)
13. Rules that apply everywhere (limits, levels, points, blocks)
14. Scenario table: "I did X and Y happened"
15. Things in the code that look like quirks (check these first when testing)
16. Colors, messages, and light/dark mode
17. Change log: what changed from 20 Nov to 4 Dec 2026

---

## 1. Before you start: the moving parts

The app talks to three outside systems. Most "it does not work" reports trace back to one of them.

| Part | What it does | What breaks when it is missing |
|---|---|---|
| **Firebase Auth** | Gives every phone an anonymous user id (uid) on first launch. Google sign-in links that uid to a Google account. | App cannot start. You see "Could not connect. Check your network and try again." |
| **Firestore + `firestore.rules`** | Stores incidents, votes, profiles. The rules are the real enforcer of limits, levels, points, roles. | Reads or writes fail with "permission denied" if the rules are not published, or an index is missing. |
| **Proxy (`proxy/`): hosted on Cloudflare Workers, or locally on port 3000** | Holds the Groq key. Does AI triage (`/triage`), Radar AI chat (`/chat`, with GPT-OSS 120B on Groq), and the safe route (`/detour`). It checks your Firebase ID token. | Triage falls back to the offline keyword classifier. Chat says "Radar AI is not reachable". The safe route falls back to the public OSRM router, asked straight from the phone. |

Why the proxy exists: the app must never contain the Groq API key, so the phone asks the proxy, and the proxy asks Groq. The same code runs in two places: `proxy/src/worker.js` on Cloudflare Workers (the hosted proxy, reached over HTTPS from anywhere), and `proxy/src/server.js` with Express on your PC for development. The Worker keeps the Groq key as a Worker secret and accepts browser calls only from the web origins in `ALLOWED_ORIGINS`.

**Local proxy on a phone.** Over USB the local proxy is reached through `adb reverse tcp:3000 tcp:3000`, which makes `localhost:3000` on the phone point to your PC. **The adb link drops often.** Unplugging the cable, the phone sleeping or reconnecting, or adb restarting all clear it. Then the phone says "Radar AI is not reachable" while web still works, because the browser runs on the laptop itself. Check with `adb reverse --list`. An empty list means you need to run the reverse command again. With the hosted proxy none of this applies.

**Expired sign-in tokens.** If the proxy answers 401 (the Firebase ID token expired), `ProxyClient` asks Firebase for a fresh token and retries once, so long sessions keep working. The proxy also allows a little clock difference when checking token times.

**Firestore indexes.** The map and My Reports run queries that need composite indexes (listed in `firestore.indexes.json`). Without them Firestore answers `failed-precondition: The query requires an index`, and the screen shows a red "Could not load..." message. On 20 Nov the map showed only your own reports for this reason. Both indexes are now created in the console (**Firestore Database > Indexes > Composite**).

**Rules after code changes.** Publishing new code does not update Firebase. When `firestore.rules` changes (it did on 20 Nov, for profile photos), paste it into **Firestore Database > Rules** and click **Publish**. A greyed-out Publish button means the console already has the same text.

Why the Ask Radar AI button can be missing: `main.dart` builds the chat service only when `PROXY_URL` in `dart_defines.json` parses to a valid URL. No URL means no proxy client, and the UI hides the button. The Safe route button stays, because `FallbackDetourService` can route without the proxy (section 8).

---

## 2. Launch

### 2.1 Splash screen
**What you see:** a light off-white screen with the HazardRadar AI logo and the line "See the risk before you walk into it." in a serif font. It fades in, stays about 2.5 seconds, then fades into the app over 0.6 seconds.

**Why:** `SplashScreen` starts a 2,500 ms timer, then calls `pushReplacement` with a fade transition to `HomeScreen`. The logo is drawn in code (`AppLogo.splash` in `lib/ui/common/app_logo.dart`), so no image file is needed. The splash keeps the light version in both modes.

### 2.2 Loading spinner right after the splash
**What you see:** a dark navy spinner on the background, for about a second or more.

**Why:** `HomeScreen` runs `session.start()`: it signs in anonymously (or reuses the existing user), loads or creates `users/{uid}`, and, if you earned a level with points, applies it. The spinner shows until that future finishes. At the same time it starts `enrichPending`, which quietly re-sends your earlier offline-classified reports to the AI.

### 2.3 "Could not connect. Check your network and try again."
**What you see:** that sentence in a red block, a Retry button, and (debug builds only) the real error text underneath in monospace.

**Why:** `session.start()` threw: no internet, Firebase Auth blocked, anonymous sign-in not enabled in the console, or the profile read/create was denied by the rules. Debug builds print the exact exception (`kDebugMode`); release builds hide it on purpose so users do not see technical text.

**If it looks broken:** copy the debug line and send it to me. Pulling down on this screen also retries.

### 2.4 First run only: permission prompts
**What you see:** a location permission dialog when the map first opens. A camera permission dialog appears the first time you tap the photo box in the report wizard (or a photo-library prompt the first time you choose from the gallery).

**Why:** the map calls `_locate()` in `initState`. `GeolocatorLocationService` checks that the phone's location switch is on, then asks for permission if it is `denied`. The follow-up GPS stream (for the nearby alert) starts only after that first lookup finishes, so two permission requests never overlap.

### 2.4a Agreements box ("Before you continue")
**What you see:** after Google sign-in, until this account has accepted once, a box titled "Before you continue" with the Privacy Policy, Terms of Use, and Community Guidelines. Each has a **Read** link that opens the full text, and an "I accept the …" checkbox. **Accept & Continue** turns on only when all three are ticked. Tapping outside or pressing Back does nothing.

**When:** only for accounts (Google or staff email), never for guests. It comes before the "Your name" box.

**Why:** an account links reports and votes to a real person, so the person must agree to the rules first. `HomeScreen._ensureLegalConsent` checks `users/{uid}.legalAcceptedAt` and, as a backup, `AppSettings.hasAcceptedLegal(uid)` on the device (`SharedPreferences`, key `legalAcceptedUids`). Accepting saves both: the server time in `legalAcceptedAt` (so no device asks again, including web runs on a new localhost port) and the device list (so it works offline). An account that accepted on a device before this was saved online is uploaded quietly at its next start. `firestore.rules` (`isLegalAcceptance`) let a user set only their own `legalAcceptedAt`, only once, and only to the server time.

**If it looks broken:** the box coming back after you accepted on the same device means the app data was cleared.

### 2.5 "Your name" box
**What you see:** a dialog titled "Your name" with your Google name already typed in, and a single **Save** button. There is no Cancel, and tapping outside does nothing.

**When:** right after you sign in with Google (after the agreements box), and on any app start where a Google or staff email account has no name saved yet. Guests never see it.

**Why:** names identify people to admins in the user manager, and the top bar shows your name. `HomeScreen._afterLoad` checks `session.hasAccount` and `displayName`, then opens `askDisplayName(required: true)`. Saving calls `setDisplayName`, allowed by the `isDisplayNameUpdate` rule (1 to 40 characters, only your own profile). A green "Name saved." follows. If you save the same name that's already stored, nothing is written.

**Your chosen name is kept:** signing in with Google again no longer replaces a name you picked. The Google name is used only when the profile has no name.

**If it looks broken:** "Could not save your name. Try again." (red) means the write was refused or the connection failed. The box comes back on the next start until a name is saved.

---

## 3. The app frame

### 3.1 Top bar
**What you see:** the HazardRadar AI logo on the left. On the right, a round avatar: your photo, or your initials (for example "CM"). Guests see a person icon. A small number on the avatar is a Settings reminder (section 3.2).

**Why:** `_AccountButton` in `home_screen.dart` shows only the avatar, so the bar stays uncluttered on small phones; its accessibility label still reads "Account: [name]". Your name and level title are in the Account sheet and Settings. The photo comes from `avatars/{uid}` and is loaded once per account (`_syncAvatar`), not on every tab switch. Tapping the button opens the Account sheet (section 11).

### 3.2 Bottom tabs
**What you see:** Radar, My Reports, (Dispatch for staff only), Settings.

**Why:** the Dispatch tab appears only when `profile.isStaff` (role exactly `DISPATCHER` or `ADMIN`). The role is read from your Firestore profile, not from the tier number. The profile reloads on every tab switch, so a role changed in the Firebase console shows up after you tap any tab.

The tabs live in an `IndexedStack`, which keeps every tab alive. That is why the map keeps its position and your chat stays when you switch tabs and come back.

**Count badges on the tabs (since 27 Nov).** A number on a tab says what changed since you last opened it. `TabBadgeTracker` (`lib/ui/common/notification_badge.dart`) remembers what each tab looked like when you last saw it, and counts the difference:
- **Radar:** new public hazards that arrived since you last opened the map.
- **My Reports:** your reports whose status, crew, city note, or AI result changed, plus 1 when a Level 3 user still has no focus badge.
- **Settings** (and the avatar): 1 when an account has no saved name, and 1 when the account is Warned, Suspended, or Banned.
- **Dispatch** (staff): open tickets plus quarantined reports waiting for review, plus (admins only) Warned, Suspended, or Banned users. Its sub-tabs (Queue, Quarantine, Users, Analytics) show their own count pills (section 12).

The first snapshot after launch only records a baseline, so old reports never count as new. Opening the tab clears its badge. The counts are computed on the phone from data the app already streams; nothing extra is stored.

### 3.3 "Report hazard" button
**What you see:** a rounded "Report hazard" button with an alert icon at the bottom right, on the Radar tab only.

**Why:** `onReport` is passed to the frame only when the Radar tab is selected (`tab == 0`). Tapping it does three things in order:
1. Reloads your profile so the daily count is current. If that fails you get the toast "Could not check your account. Try again."
2. Checks the daily limit with `ReportLimitPolicy`.
3. Opens the wizard.

Outcomes of the limit check:
- **Guest with 3 reports today:** the Account sheet opens with the text "Guests can file 3 reports a day, and you reached that today." because the fix is to sign in with Google (limit becomes 10).
- **Civic Scout with 10 today:** the toast "You reached today's limit of 10 reports. It resets at midnight."
- **Suspended or banned:** a toast saying the account cannot file reports.
- **Otherwise:** the wizard opens.

Why check before the camera: the Firestore rules are the real limit, but without this check the user would take a photo, write a note, then be rejected at the end. The phone copy exists only for a clear early message.

"Midnight" means midnight in the Philippines (UTC+8), because `philippineDay()` shifts the clock before taking the date.

### 3.4 Warning banner
**What you see:** an amber bar above the map: "Your account has a warning from a moderator..."

**Why:** your `accountStatus` is `WARNED`. An admin set it in the Users tab. You can still report and vote.

---

## 4. Radar tab (the map)

### 4.1 The map and its first load
**What you see:** a spinner, then a map of OpenStreetMap tiles with a soft off-white tint, centered on you at zoom 15.

**Why:** the map has no center until `_locate()` finishes. It waits for the permission answer and one GPS reading. If location is on and inside the Philippines, it centers on you. If location is off, denied, or outside the Philippines, it centers on the fallback, Mandaue City (10.3236, 123.9322).

Tiles are tinted by one colour filter over the whole tile layer (`map_style.dart`) at about 55% colour, so they match the app palette without becoming grayscale. Applying it once to the layer, instead of once per tile, keeps panning smooth on slower phones. Tile loading is bounded and throttled, rotation is locked (an accidental two-finger twist no longer tilts the map), and camera moves are animated. Tiles are cached on the phone up to 150 MB (`tileCacheBytes`), so revisiting an area works with a weak connection. The OSM tile server is for development only; the "OpenStreetMap contributors" credit at the bottom right is required by its licence.

**Why you cannot leave the Philippines:** `CameraConstraint.contain(bounds: philippinesBounds)` with a minimum zoom of 5. Dragging past the edge stops. This also protects the app from out-of-country data.

### 4.2 Your position dot
**What you see:** a small dark dot with a light ring. It follows you as you walk.

**Why:** drawn from `_fix`, the latest reading of the live GPS stream. It updates only when you move 15 m or more (`distanceFilter: 15`), so a phone lying still does not keep redrawing the map. The accuracy circle that briefly surrounded the dot was removed again; the GPS chip shows the accuracy instead.

### 4.3 Hazard pins
**What you see:** round pins coloured by risk (green Low, amber Medium, red-orange High, a separate colour for In progress) with a category icon.

**Why:** `watchActivePublic()` subscribes to a Firestore query: public incidents with status ACTIVE or IN_PROGRESS, newest first, at most 150. Because it is a live snapshot stream, new reports and status changes appear without refreshing. Resolved, quarantined, and private reports are never in this query, so they disappear from the map as soon as their status changes.

The query needs a composite index (visibility ASC, status ASC, createdAt DESC). Without it Firestore returns an error and the map shows the red "Could not load hazards. Tap to try again." label. On Android you may still see your own reports then, because they come from the phone's local cache, not the server.

Pins outside the Philippines, or documents missing a category, risk, summary, or valid coordinates, are skipped silently (`tryFromFirestore` returns null) so one bad document cannot crash the map.

### 4.4 Number blocks (clusters)
**What you see:** a rounded-square block with a number (99+ at most), coloured by the worst risk inside it.

**Why:** at zoom below 16, pins that fall in the same 64-pixel screen cell are grouped (`clusterPins`). The block shows the count and the highest risk (High, then Medium, then Low). Rounded squares versus round pins keep the two from being confused. Tapping a block glides in by 2 levels, capped at 16, where every pin is drawn separately.

Pins regroup only when the whole-number zoom changes, and the clusters and markers are remembered between frames, so pinching does not recompute everything.

### 4.5 Search box
**What you see:** "Search: high risk, pothole, HZD id" at the top left.

**Why:** a purely on-device filter over the 150 loaded pins. Each word you type must be the start of a word in the report. It checks:
- the reference (HZD-xxxxxx, the first 6 characters of the document id, upper-cased),
- the category,
- the risk ("high", "medium", "low", and the word "risk"),
- the status ("active", "in progress"),
- "verified" (net votes +3 or more),
- the words of the AI summary.

Capital letters and word order don't matter, so `High Risk`, `high`, `pothole high`, and `in progress` all work. Matching the start of a word means `low` does not match "slow" and `pot` matches "Pothole".

The **×** at the end of the field clears it.

**The map moves to the matches** about 0.6 seconds after you stop typing (`_flyToMatches`). One match is centered at street zoom 17. Several matches are fitted on screen, with room left for the search box and the legend. No match shows a red "No matching hazards on the map." It does not query Firestore, so it can only find reports currently loaded.

### 4.6 Filter dropdown
**What you see (since 5 Dec):** one button showing the chosen filter and its count ("All 8"). Tapping it opens a list: All, High risk, Pothole, Electrical, Flooding, Obstruction, Lighting, Other, each with a count and a tick on the chosen one. It sits on the left of the **Ask Radar AI** button. Before 5 Dec every filter was its own chip in a scrolling row, which took a whole row of a phone screen.

**Why:** the number counts matching pins in the loaded list, regardless of what is in the search box. Choosing a filter and typing in search are combined (both must match). Choosing a filter also moves the map to the matching pins, the same way as search. "All" with an empty search leaves the map where it is.

### 4.7 Legend, GPS chip, and buttons
- **Legend:** static colour key.
- **GPS chip:** "GPS ±12 m" shows the accuracy radius reported by the phone. "GPS on" means no accuracy was given. "GPS off · showing Mandaue City" means there is no fix, so the map is on the fallback centre.
- **Recenter on me (target icon):** glides to your last known position at zoom 16 right away, then to a fresh fix when it arrives. If there is no position or it is outside the Philippines it shows "Location is off."
- **Safe walking route (route icon):** always shown, because the route can be planned without the proxy. See section 8.
- **No zoom buttons:** the + and − buttons added on 26 Nov were removed again on 3 Dec; pinch (phone) or scroll (web) to zoom.
- **Ask Radar AI** sits on the right of the filter dropdown at the top (section 7).

### 4.8 Red-orange banner: "New high-risk report"
**What you see:** a banner with the category and HZD number. Tap to fly to the pin and open its sheet, or tap the X.

**Why:** the first Firestore snapshot only records which ids exist (`_seen`). Every later snapshot compares against it, and any new High-risk id raises the banner. That is why the first load never shows a banner for old reports. If you re-subscribe after an error, the seen ids are kept so old reports do not look new.

### 4.9 Red-orange banner: "High-risk hazard nearby"
**What you see:** "Pothole about 64 m from you. Tap to open."

**Why:** whenever your position or the pin list changes, `nearestUnwarnedHigh` looks for the closest High-risk pin within 100 m that has not already alerted. Each hazard alerts once per app session (`_warned`). It is removed automatically if that hazard leaves the map (resolved or quarantined). If the nearby alert and the new-report banner are about the same hazard, only the nearby one shows.

**Why you may not see it:** you must be within 100 m, the hazard must be High, and the phone must have moved at least 15 m or have refreshed the pin list after you arrived. A hazard you already dismissed will not alert again until you restart the app.

### 4.10 "Could not load hazards. Tap to try again."
**What you see:** a red-orange label under the chips. In debug builds an off-white box under it shows the full error text. You can select that text, and the copy icon puts it on the clipboard ("Error copied." in green). The same text is printed in the `flutter run` terminal as `Radar map load error: ...`, where a Firebase index link can be clicked.

**Why:** the stream emitted an error (no internet, missing index, rules not published). A Firestore stream stops after an error, so tapping the label creates a brand-new subscription. The box has a maximum height and scrolls, so a long Firebase link never covers the map.

---

## 5. Hazard sheet (tap a pin)

### 5.1 Opening
**What you see:** a sheet covering about 42% of the screen, with a handle bar. It snaps between 42% and 94%. A "Swipe up for photo proof and voting" button also expands it.

**Why:** `DraggableScrollableSheet` with snap sizes 0.42 and 0.94. The short view shows only what a commuter needs at a glance: risk badge, reference and status, category, distance, and the AI summary. Everything else is below the fold to keep the first view quick.

### 5.2 Badges
Badges are borderless, softly tinted pills (`status_style.dart`).
- **High/Medium/Low risk:** from the stored `riskLevel`.
- **HZD-xxxxxx · Active / In progress:** status. "Resolved by city" and "Disputed" exist for staff views. The copy icon next to it ("Copy reference") puts the HZD id on the clipboard, handy for asking Radar AI or telling staff.
- **Verified hazard:** shown in green when `netVotes >= 3`.

### 5.3 Distance line
**What you see:** "64 m away", "1.3 km away", or "Distance unknown".

**Why:** the sheet reads your position once when it opens and measures the straight-line distance. "Distance unknown" means the phone could not give a position. This same number decides whether you may vote.

### 5.4 AI summary box
**What you see:** sage box titled "AI summary", or "Summary (offline, pending AI review)".

**Why:** each incident stores `aiProcessed`. True means Groq classified the note. False means the phone used the offline keyword classifier because the proxy was unreachable when the report was filed. The app retries those in the background at the next launch (`ReportEnricher`), and the owner's rules allow exactly one AI update per report.

### 5.5 Photo
**What you see:** the photo, a spinner, or a "Load photo" button, or "Visual evidence unavailable".

**Why:**
- With **Data saver off** (default), the photo loads when the sheet opens.
- With **Data saver on** (Settings), a "Load photo" button shows and nothing is downloaded until you tap it.
- "Visual evidence unavailable" means the photo document is missing, not valid Base64, or the download failed. Photos are stored in Firestore as Base64 text in `incidents/{id}/photo/main`, not in Firebase Storage.
- **Tap the photo** ("View full-screen photo") to open it full screen. Pinch to zoom (`InteractiveViewer`), and close with the × ("Close photo"). The 150 KB photo is small, so details such as a crack's width are easier to judge zoomed in.

**Report date (since 5 Dec):** right under the category title, next to the distance: "91 m away · Reported 23 Nov 2026 10:36 PHT" (Philippine time, UTC+8, with the year). It used to sit in the details line further down, where it was easy to miss.

### 5.6 Details block
Coordinates (5 decimals), photo size in KB, "Reported by a [level]", the reporter's note in quotes, the recommended action (red-orange rule on the left), and the assigned crew once staff set one.

### 5.7 Vote buttons: "Still here" and "Fixed or fake"
**What happens when you tap, in order:**
1. **Guest (Level 1):** the Account sheet opens with "Voting needs a linked Google account." If you complete Google sign-in, the same vote continues automatically with your new profile. If you cancel, nothing is sent.
2. **Own report:** "You cannot vote on your own report."
3. **No location:** "Turn on location to vote."
4. **More than 200 m away:** "Voting opens within 200 m of the hazard."
5. **Otherwise:** the vote is saved and a green block says "Vote recorded."

Every blocked or failed vote message above appears as a red block just above the buttons, where your eyes already are. "Vote recorded." and "Report flagged. It is hidden from the map." are green.

**Why these rules:** voting is the community's spam filter, so it needs a real identity (Google), physical proximity (200 m), and one vote per person. The rules enforce identity, ownership, and one vote per person. The app measures your distance with your GPS before it sends the vote. A location request gives up after 5 seconds and then uses the last reading the app already has, so a slow browser location answer (common on the web while the map is also tracking you) no longer leaves the vote hanging.

**Vote weight:** Level 2 counts 1. Level 3 and above count 2. "Still here" adds the weight, "Fixed or fake" subtracts it.

**Verification and quarantine:** the total is `netVotes`. At +3 the report shows "Verified hazard". At -3 or lower the report becomes QUARANTINED in the same transaction and vanishes from the public map. Voting uses a Firestore transaction so the vote document and the new total are always written together.

**After voting:** both buttons are disabled for that sheet (`_voted`). "You already voted on this report." appears if the vote document already existed, for example from another device.

**The result shows right away (since 21 Nov).** The vote transaction returns the new net total (`VoteRepository.cast`), and the sheet uses it at once instead of the number it had when it opened:
- **+3 or more:** green "Verified. Enough commuters confirmed this hazard is still there.", the **Verified hazard** badge appears, and the tally reads "Verified by the community".
- **-3 or lower:** green "Thanks. Enough commuters marked this report as fixed or fake, so it is now hidden from the map and sent to a moderator for review." The buttons stay off, and the Flag button disappears. The same transaction writes a public transparency entry (section 9.1).
- **Anything else:** green "Vote recorded." with the updated "N more to verify".

All three are green because the vote itself worked; quarantine is the community doing its job, not an error.

**Quarantined reports** show a black "Community disputed report" panel and disable voting. You only see this if you own the report or are staff.

### 5.8 "Flag as spam or duplicate (Sentinel)"
**What you see:** a text button, only for Level 3 users who are not staff, and only on reports that are not theirs, not already quarantined, and not already flagged by them.

**Why:** it is the Sentinel privilege. A confirmation dialog warns that the report leaves the map immediately. On confirmation it sets `visibility: QUARANTINED` and `flaggedBy`. Staff do not get this button because they have their own quarantine tools.

### 5.9 Vote tally line
"+2 net · 1 more to verify" or "Verified by the community". The number needed is 3 minus the current net votes.

---

## 6. Report wizard (4 steps)

The progress strip at the top shows Location, Photo, Notes, Review. The **Next** button always checks the current step first. If the step is not valid, the reason appears in a red block above the buttons instead of moving on.

### 6.1 Step 1: Location
**What you see:** "Finding your location...", then "Confirm the hazard location": a map with a drop-pin in the centre, and chips for GPS accuracy, geohash, position, and metres moved. A small shadow marks the exact street point; while you drag, the pin lifts above it, and when you let go, it drops back.

**Why the drop-pin:** it shows clearly which point is being reported while the map moves under it, the way most map apps do. Only the pin and the chips redraw during a drag (the map itself is not rebuilt, and the geohash is worked out once per move), so dragging stays smooth.

**Why:**
- The wizard asks for a **real GPS fix only**. It never uses the Mandaue fallback, because a report filed at the wrong place would send crews to the wrong street. If there is no fix you see "Turn on location to file a report." with a **Try again** button.
- You can drag the map to move the pin, but only up to **100 m** from your GPS fix. If you drag further, the pin stops at 100 m and the map snaps back when you lift your finger (`_onMapEvent`). Reason: a commuter may be across the street from a hazard, but cannot report one 2 km away.
- The geohash is a short text code for the pin's cell; it is stored with the report and used for the admin hotspot ranking.
- The minimum zoom is 15, so you cannot zoom out far enough to lose your place.
- The blocker text "Reports can only be filed inside the Philippines." appears if the pin is outside the country bounds.

### 6.2 Step 2: Photo
**What you see:** a box "Tap to take a photo" and a **Choose from gallery** button. After the photo: the image and chips such as "Compressed: 112 KB JPEG" and "Limit: 150 KB". Tap the picture to retake. A reminder under it says "Stay safe: never stand in traffic or touch wires. Avoid faces and plate numbers."

**Why:**
- The **camera** is the main way, so the photo is usually of the scene right now. **The gallery** was added on 26 Nov so a photo you already took can be used. The location still comes from your live GPS (step 1), never from the photo, so the 100 m pin rule still applies.
- The app scales the photo to at most 1080 px and compresses it as JPEG, trying quality 80, 65, 50, 35, 25 in turn, and keeps the first result at or under 150 KB. If none fits it says "That photo is too large to send. Try again."
- Why 150 KB: the photo is stored as Base64 inside a Firestore document (document limit 1 MiB, rules cap 900,000 characters), and the free 1 GiB storage must hold many reports.
- "Could not use the camera." means the picker or compressor threw an error. In debug builds the real error is printed under it. The web build had a bug here (fixed in commit e94e79a: the web compressor does not support file compression, so the code uses `compressWithList`).
- Canceling the camera or the gallery leaves the previous photo (or none). With none, Next says "Take a photo of the hazard."

### 6.3 Step 3: Notes
**What you see:** a text box "What did you see?" with a counter to 500 characters.

**Why:** the note is what the AI reads. English, Tagalog and Cebuano are all handled (Groq on the proxy, and the offline keyword list covers all three). Empty notes are blocked with "Describe the hazard in a few words."

Important side effect: **changing the note clears the AI result** (`setNote` sets triage to null). If you go back and edit, the review step re-runs the AI. This prevents publishing a result that no longer matches the text.

### 6.4 Step 4: Review
**What you see:** "Radar AI is reading your note...", then a risk badge, "Classified by Radar AI" (or "Classified offline"), the category in large serif, the summary, and a "Recommended action" line.

**Why:** `FallbackTriageService` calls the proxy `/triage`. If that fails (proxy off, no internet, timeout, bad JSON) it uses `KeywordTriageService` on the phone. Offline rules are checked in this order: Electrical (High), Flooding (Medium), Lighting (Low), Pothole (Medium), Obstruction (Low), otherwise Other (Low). Keywords match whole words only, so "baha" (flood) does not match "bahay" (house).

So offline classification is a cruder guess. The review page tells you so: "Radar AI was not reachable, so the phone classified this from your words. The AI will check it again when you are back online."

The Publish button is greyed out until a result exists. If the AI step itself fails you see an error with **Try again**.

### 6.5 Publish
**What happens:** the report document and the photo document are written, your daily counter, +10 CTP, and `reportsTotal + 1` are updated in one Firestore transaction (all three succeed or none do), and the wizard closes with a green "Report sent. Thank you." The Radar tab then refreshes your profile.

**Why it can be refused:** "The report was refused..." means `firestore.rules` rejected the write: rules not published, daily limit already reached on the server, suspended/banned status, bad field shapes, or photo too large. Other failures show "Could not send the report. Check your connection and try again."

**Why points come at publish:** the rules deliberately allow only a +10 CTP step in the same write as a new report, so points cannot be self-awarded any other way. There are no Cloud Functions on the Spark plan; the rules are the referee.

### 6.6 Back button
Hidden on step 1. On other steps it goes back one step. The phone's system back button leaves the wizard and discards the draft.

---

## 7. Ask Radar AI (chat)

**Where:** the "Ask Radar AI" button on the right of the filter dropdown. Hidden when there is no proxy.

### 7.1 What it sends
Your question (max 500 characters), **20 hazards** (id, HZD reference, category, risk, status, summary, and the Philippine date and time it was reported), up to 6 earlier messages, the selected mode, and a **report status summary**. Reporter ids and notes never leave the phone.

**Report status summary (since 21 Nov).** Active and in-progress counts come from the loaded map pins. Resolved and quarantined counts, and the 10 newest resolved or moderated reports (HZD id, category, what happened, reason, crew), come from the public transparency log. The proxy checks every number and label against fixed limits and adds a fixed explanation of each status to the prompt, so Radar AI can answer "How many are in progress?", "What was resolved recently?", "Which crew fixed HZD-…?" or "What does quarantined mean?". If the log cannot be read within 3 seconds, the question is still sent without it. The **Report status** quick prompt asks the counts in one tap.

**Which 20 hazards (since 4 Dec):** the nearest ones, except that the 5 newest reports anywhere are always included, and so is any hazard whose HZD reference you typed. Without that, "What is the latest report?" or "What about HZD-…?" could not be answered when the hazard was far away. Dates carry the year so the AI never has to guess one. Since 5 Dec the 2 newest verified reports are always included too, and each incident carries "verified" and "netVotes".

**Latest verified, fixed, and fake (since 5 Dec):** the status summary also carries a "latest" block: the newest verified report on the map, the newest resolved report, and the newest quarantined report. The map now watches the 30 newest transparency entries (was 10) so one busy kind never pushes the other out. Everything is rebuilt from the live Firestore streams at the moment of each question, so the answer is never older than the map. Before, the AI had no verified flag at all and only a mixed list of 10 log entries, so "latest verified" or "latest fake" was a guess.

**Live updates (since 5 Dec):** while the app runs, the map compares each new snapshot with the last one and posts a **Live update** note in the chat for a new report, a report a crew started, a report that just became verified, and new resolved, quarantined, restored, or removed log entries. The first snapshot never posts (otherwise opening the app would flood the chat), and only the newest 5 notes are kept. These notes come from the app, not the AI, so they cost nothing and cannot be made up.

**Places (since 5 Dec):** when you name a city, barangay, street, or landmark, the AI answers with a "findPlace" action carrying only the name. The app looks it up on OpenStreetMap's Nominatim (inside the Philippines only; just the place name is sent, never your location), glides the map there, and asks the same question again with the distances measured "from" that place. The second answer lists hazards within about 3 km and gets a **Show … on map** button. The app follows only one place per question, so the AI can never make it loop, and an unknown name gets a plain "I could not find … on the map." 

**How it answers (since 4 Dec):** the proxy's fixed instructions tell Radar AI how to handle each kind of message: hazard questions from the data only (and "I cannot see it" rather than a guess), corrections (apologise, re-check, correct), thanks and small talk (one short sentence), feedback about the app (thank you, plus a **Send feedback** button that opens the feedback form; the app accepts only that fixed action), and off-topic questions (a polite refusal). "Latest report" means the newest reported hazard; the status summary is used only for questions about what was resolved or moderated.

**Why the map centre, not your GPS:** you can pan to another area and ask about it. The 20-hazard cap and 6-message history keep the request small and cheap.

### 7.2 Modes
The chips at the top are **Ask commuter** and **Safe detour**. The Risk analysis and Recommendations chips were removed on 5 Dec to save space; the "Area risk", "Top repairs", "Pedestrian tips" and "Fallen wire" quick prompts still use those modes, and a plain question gets the same answer.
- **Safe detour:** answer, then offer a "Pick a destination for a safe route" button. The app adds that button itself; the AI cannot.
- **Ask commuter:** a 3-question interview (how are you travelling, where to, did you see a hazard). Answers stay on the phone and are combined into one question at the end. If you say "Yes" to seeing a hazard, the app reminds you to open the pin and vote. **The chat never casts a vote itself.**

**Tapping a mode chip asks right away (since 23 Nov).** Safe detour sends a ready-made question for that mode at once, so a tap always gives an answer; Ask commuter starts the interview. Quick-prompt chips along the bottom set a mode and send a ready-made question.

### 7.3 Action buttons inside answers
"Show pothole on map", "Show Cebu City on map", and "Report a hazard" close the chat and then act. "Show on map" works only for incident ids that the app sent in that request, so the AI cannot point you at something you were never shown. Unknown action types are dropped.

### 7.4 Messages you may see
- "Radar AI is checking the map..." with a moving indicator while waiting.
- A **Copy reply** icon under each answer; green "Reply copied." when tapped.
- "Radar AI is not reachable right now. Try again in a moment." proxy off or unreachable.
- "Radar AI gave an empty answer. Try asking again." the proxy replied without text.
- "Keep your question under 500 characters." / "Type a question first."
- Quick taps while waiting are ignored, so you cannot flood the proxy.

Error messages in the chat appear as a red block at the end of the conversation.

The conversation survives closing the sheet and switching tabs, because the controller lives in the map's state. The restart icon ("Start over") clears it.

**The model:** the proxy sends the chat and triage prompts to OpenAI's open-weight GPT-OSS 120B (`openai/gpt-oss-120b`) on Groq, chosen for fast answers and dependable strict-JSON output. The proxy setting `GROQ_MODEL` can switch it without an app update.

---

## 8. Safe walking route

**Steps:** tap the route button, then tap a destination on the map.

**Why:**
1. It needs your GPS (otherwise, in red: "Turn on location to get a walking route from where you are.").
2. A panel says "Tap your destination on the map." with Cancel.
3. The phone sends your position, the destination, and up to 50 High and Medium hazards nearest the **middle of the trip** to the proxy `/detour`. Using the middle means hazards near the destination are not crowded out by hazards near you.
4. The proxy (`findSafeRoute` in `proxy/src/detour.js`) plans the route with a first request, then up to four detour rounds:
   - It asks the public OSRM router for its walking routes.
   - It measures how close each route line comes to each hazard. It measures to the line itself, not only to the route's corner points, so a hazard between two corners is not missed.
   - A route that stays at least **30 m** (`SAFE_METERS`) from every hazard wins, and the shortest of those is chosen. When none is that clear, the one that keeps farthest away wins.
   - If every route passes closer than 30 m, it takes the closest hazard and asks OSRM for extra routes through points placed beside it in **8 directions**, first 60 m away, then 100, 150, and 200 m in later rounds. Then it picks again.
   - Detours are allowed up to 4 times the shortest route, or 3 km extra, whichever is more, so a route that goes fully around a block can still be found.
   - Only a hazard within 10 m of your start or destination is skipped (it cannot be avoided); hazards 10 to 30 m away are still routed around.
5. The route is drawn, a **destination marker** marks where you are going, and the camera zooms to fit both lines. The panel shows, for example, "1.3 km · 18 min walk · stays 140 m from High and Medium hazards" (or "no High or Medium hazards nearby"), plus a small color key.
   - **Green:** the suggested route, when it keeps at least 30 m from every High and Medium hazard, or when it is clearly safer than the shortest way.
   - **Red, semi-transparent, drawn on top:** the shortest route the router offered, when it passes within 30 m of a hazard. It is drawn on top (since 22 Nov) so both lines stay visible where they share a street. The proxy returns it as `direct` next to the chosen route, so you can see what the detour avoids.
   - When the shortest route is already safe, the proxy sends no `direct` route and only the green line shows.
   - When no route keeps clear, the one route is drawn **red**. Colors are fixed, so they look the same in light and dark mode.
6. If no safe route exists, the panel says so plainly: "Warning: passes within 12 m of a High or Medium hazard. No safer route found." It never pretends the route is safe. Low hazards are not avoided (a small crack is not worth a long detour), so the line may cross a green pin. The panel sits under the filter row so it never covers the legend, GPS chip, or buttons.
7. **Reroute suggestion (since 3 Dec).** While a route is showing, the app checks it again when the hazards change. If a High or Medium hazard is now within 30 m of your route and a safer one exists, a panel says "Hazard on your route — safer detour available." with **Keep current** and **Switch route**. If the route is still safe, nothing happens.

**Fallback without the proxy (since 3 Dec).** `FallbackDetourService` tries the proxy first. If the proxy is not configured, cannot be reached, or refuses (for example the 6-a-minute limit, or a timeout), the phone asks the public OSRM router directly (`OsrmDetourService`, with a second public server as a backup) and picks the safest route on the phone with the same 30 m rule, in up to two detour rounds (80 m, then 150 m, in 4 directions). It sends only coordinates: no sign-in token, user id, or note. Only "Pick a destination within 10 km." from the proxy is shown as is, because the fallback would refuse the same trip.

The phone waits up to **45 seconds** for the proxy, longer than the 8 seconds used for chat and triage, because the extra rounds take time.

**Messages (all red):**
- "Turn on location to get a walking route from where you are."
- "Pick a destination within 10 km." / "Pick a destination inside the Philippines."
- "The route took too long to plan. Try a closer destination." / "The route service is not reachable. Avoid the red pins and stay on main roads." / "No walking route was found." (the proxy failed and the direct router failed too)
- "Could not plan a route. Avoid the red pins and stay on main roads." (an unexpected error)
- "Too many route requests" no longer appears: when the proxy refuses for that reason, the fallback answers instead.

Low-risk hazards are not avoided on purpose: only High and Medium are sent. The public OSRM servers are demo-only; a release needs a hosted provider. After a proxy change, restart the local proxy (`Ctrl+C`, then `npm start`) or redeploy the Worker (`npx wrangler deploy`), or the old route logic keeps running.

---

## 9. My Reports tab

**Guest card (sage):** shown only to Level 1. "Sign in with Google" opens the Account sheet.

**Profile card:** level, title, focus badge if any, **trust points (CTP)** on the right, a progress bar, and three numbers.

**Interactive points bar (since 5 Dec):** every user sees the bar, including Sentinels and staff (a full bar with "Highest citizen level reached." or "City staff level."). It animates to the new value, shows how many points are left ("130 to go"), and a tap opens **Trust points**: reports filed × 10, reports resolved × 10, any other adjustment so the lines always add up, the total, and the three citizen levels with a tick on each one reached. The account sheet uses the same bar.
- **CTP** are earned +10 when you publish a report and +10 when staff resolve one of your reports.
- **Reports** = `reportsTotal`; **Resolved** = `reportsResolved`; **Accuracy** = resolved ÷ total, shown as a percent (0% when you have no reports).

**Level progress:**
- Level 1 to Civic Scout: 50 CTP, **or** sign in with Google immediately.
- Civic Scout to Neighborhood Sentinel: 250 CTP **and** at least 85% of your reports resolved by the city.
These are checked when the app starts a session (`LevelPolicy.dueUpgrade`) and the profile is then updated. The rules re-check the same numbers, so a modified app cannot award itself a level. When a level appears during later refreshes, the toast "Level up: you are now a ..." shows.

**Focus badge picker:** appears for Level 3 and above who have no badge: Roadway Watch, Grid Guardian, Hydro Monitor. After you pick one the picker disappears, so the app gives no way to change it.

**Filter chips (All / Active / In progress / Resolved)** show counts for your own reports and filter the list.

**Search (since 26 Nov):** "Filter by HZD reference, category, or summary" narrows your list by HZD id, category, risk, AI summary, or city note. It works with the chips (both must match). The × clears it.

**Report cards:** coloured left edge by risk, status badge, risk badge, "Pending AI review" for offline-classified reports, summary, the time it was filed, "Crew: ..." once staff assigned one, and "City note: ..." when staff resolved it. **Tap a card** to open the same hazard sheet as on the map (section 5), with the photo and votes.

**"Updated" pill (since 27 Nov):** a card whose status, crew, city note, or AI result changed since you last opened the tab carries an **Updated** pill. This is the same comparison that drives the tab badge (section 3.2).

**Pages (since 23 Nov):** lists show 5 cards per page with **Previous** and **Next**, so a long history doesn't make the tab slow to scroll. Staff lists in Dispatch are paged the same way.

**Pull down** reloads your profile and re-subscribes the list. A red "Could not load your reports. Pull down to try again." appears when the stream errored (most often a missing index on reporterUid ASC + createdAt DESC).

**Why your list is only yours:** the query filters on your uid, and the rules allow you to read your own reports even when they are private or quarantined.

### 9.1 Report transparency (every user, since 21 Nov)
**What you see:** in the **Transparency** sub-tab of My Reports (since 4 Dec; before that it sat at the bottom of the list), a **Report transparency** heading, chips **All**, **Resolved (n)** and **Quarantined (n)**, and the 30 newest city-wide entries. A resolved entry shows the HZD id, category, risk, date, **Crew:** and **City note:**. A quarantined entry shows the reason ("Community votes: marked fixed or fake" or "Flagged as spam or duplicate by a Sentinel"). Restored and removed entries say "Restored by a moderator" and "Removed as spam".

Since 26 to 27 Nov the section also has a search box ("Search transparency log: HZD id, crew, category"), a **New** pill on entries added since you last looked, and the same 5-per-page paging as your reports. The list is live: a new entry appears without pulling down. The Transparency sub-tab shows a count of new entries, which is added to the My Reports tab badge, and clears when you open it.

**Why it is a separate list:** other users cannot read quarantined reports, because they may contain spam text. The log lives in its own collection, `transparency/{incidentId}`, and holds only safe fields: category, risk, what happened, reason, crew, city note and date. It never holds the reporter's id, the note, or the photo, and it never shows which staff account resolved a report.

**"Reported by" on resolved entries (since 22 Nov):** a resolved entry shows "Reported by [name]" only when the reporter turned on **Settings > Show my name on my resolved reports** before staff resolved it. The switch is off by default. Quarantined, restored and removed entries never carry a name, so nobody is publicly linked to a disputed report (Data Privacy Act, RA 10173). The rules accept the name only on a resolved entry, and only when it equals the reporter's saved name with the switch on. Since 23 Nov, turning the switch on also adds your name to your reports that were already resolved (the rules let the reporter, not only staff, update the name on their own resolved entries). Turning the switch off stops new credits; entries already written keep the name.

**Why it can be trusted:** an entry can only be written in the same transaction as the real change (a vote reaching -3, a Sentinel flag, a staff resolve, a restore, or an admin purge). The rules check that its category and risk copy the report and, for resolved reports, that the crew, note and date match. Nobody can delete an entry. A later event on the same report replaces its entry, so the list shows the latest outcome.

**If it looks broken:** "Could not load the transparency log" means the rules were not republished. An empty list on an older project means nothing was resolved or quarantined since 21 Nov; an admin can run **Sync transparency log** (section 12.2).

---

## 10. Settings tab

Since 3 Dec, Settings is grouped into rounded cards with small capital headings, from top to bottom: **ACCOUNT**, **GENERAL** (theme, data saver, name credit), **PRIVACY**, **ABOUT**, and **STAFF**. Pull down to reload your profile.

### 10.1 Account
**What you see:** a round photo (or initials, or a person icon for guests), your name in large text, and "System Administrator · Level 5" (your level title and number) under it. When the account is not Active, the card is marked urgent and shows a status pill (Warned, Suspended, Banned). Below that:
- **Daily report limit:** for example "1 of 10 filed today · 9 remaining (resets at midnight PHT)", or "Reporting paused while account is suspended". It uses the same `ReportLimitPolicy` as the Report hazard button, so you see your allowance before you start a report.
- **Edit name** (Google and staff accounts): opens the "Your name" box with a Cancel button. Green "Name saved." when it works.
- **Change photo** (Google and staff accounts): a bottom sheet with **Take a photo** (front camera), **Choose from gallery**, and **Remove photo** (only when you have one). Green "Photo saved." or "Photo removed."
- **Level details** (signed-in accounts): opens the Account sheet with your points, progress, and what your level can do (section 11).
- **Sign in with Google** (guests only): opens the Google upgrade.
- **Show my name on my resolved reports** (in GENERAL; Google and staff accounts, since 22 Nov): a switch, off by default. Green "Your name will show on your reports the city resolves." or "Your name will no longer be added to resolved reports." See section 9.1 for what it does. Guests have no saved name, so they do not see it; a blocked account can still turn it off.

**Why the photo is small and separate:** the picker resizes the photo to 256 px and compresses it to at most 29 KB (`ImageAvatarPicker`). It is saved as Base64 in its own document, `avatars/{uid}`, not inside `users/{uid}`. The admin user list streams up to 200 profile documents, and keeping photos out of them keeps that list fast. The rules let only you write your photo (at most 40,000 Base64 characters, and not while banned or suspended). Only you and staff can read it.

**If it looks broken:**
- "Could not save the photo. Try again." (red, with the real error in debug builds) usually means the rules were not republished after 20 Nov, so `avatars/{uid}` is refused.
- "That photo is too large. Try another one." means even quality 25 was above 29 KB, which is rare at 256 px.

### 10.2 Theme (GENERAL)
**What you see:** a **Theme** switch, off by default, with "Light mode" or "Dark mode" under it.

**Why:** `AppSettings.themeMode` is saved on the phone under the key `themeMode`. The app does not follow the phone's own dark mode setting; it uses only your choice here. `main.dart` reads the saved choice before the first frame, so a dark-mode user never sees a light flash at launch. See section 16 for what changes in dark mode.

### 10.3 Data saver (GENERAL)
- **Data saver:** saved on the device (`SharedPreferences`), so it persists across launches. On means photos in the hazard sheet need a tap.

### 10.3a Privacy and About
- **PRIVACY:** Privacy Policy, Terms of Service, and Community Guidelines open the same texts as the agreements box (section 2.4a), so you can reread what you accepted at any time.
- **ABOUT:** **Feedback** shows the app's version details with a **Copy app info** button (green "App info copied for feedback."), to paste into a bug report. Nothing is sent from the app. **About Us** describes the project.

### 10.4 City staff
- *Guest/anonymous:* an email and password form (with a show/hide eye icon on the password) and a **Sign in as staff** button. It **replaces the guest session** on this phone. There is no Google button here (removed on 20 Nov); Google sign-in lives in the Account section. A wrong password gives a red "Wrong email or password." A sign-in without a staff role gives a red "Signed in, but this account has no staff role yet. Ask an admin."
- *Google account:* your name and email in a sage box, then:
  - **Check staff access** reloads the profile. Green "Staff access is on. Open the Dispatch tab." or red "No staff role on this account yet. Ask an admin to give [your name] the ADMIN or DISPATCHER role."
  - **Set staff password** (staff only; it says **Change staff password** once set). It asks for a password twice (at least 8 characters); the eye icon on each field shows or hides what you typed. It **links an email and password to the same account**, so your uid, role, points and reports stay the same. Afterwards the staff email form also works with your Gmail and that password, for example on a shared office computer. It needs **Email/Password** turned on in **Authentication > Sign-in method**. If it is off, the red message tells you so.
  - **Sign out.**
- *Email staff session:* "Signed in as ..." and Sign out.
- **Sign out (Google, red button):** signs out of Google and Firebase and starts a new anonymous guest. The map's hazard stream is reopened for the new user (since 23 Nov), so the map keeps updating after a sign-out. Your points and reports stay on the Google account, so signing in again restores them. The guest you become afterwards is a different, empty user. Green "Signed out. You are browsing as a guest."

**Why the staff form failed for your admin before 20 Nov:** your admin account is a Google account. It had no password, so `signInWithEmailAndPassword` could never succeed with your Gmail. Staff access for Google accounts comes from the `role` on the profile, not from a password. "Set staff password" adds one if you want both ways in.

---

## 11. Account sheet (Google upgrade)

**Guest view:** "Become a Civic Scout", a reason line (changes by what you were doing), four benefits, "Continue with Google", "Continue as guest".

**What Google sign-in does:** it **links** the Google credential to your current anonymous uid, so your guest data is kept. If that Google account already belongs to another uid (a previous install), the app switches to that existing profile instead, which is why uid changes are handled in My Reports.

After linking, `upgradeToCivicScout` raises you to Level 2, a green "Signed in with Google. You are now a Civic Scout." appears, then the agreements box (section 2.4a), and then the "Your name" box opens with your Google name filled in (section 2.5). Failure cases show red messages from the linker; in debug builds the raw error (such as `permission-denied`) is added below. Cancelling the Google picker simply closes without changes.

**Signed-in view ("Level details"):**
- **Level and title:** for example "Level 5" and "System Administrator".
- **Your numbers:** trust points, reports, resolved, and accuracy.
- **Your name** is shown here (it is no longer in the top bar).
- **Progress:** the same tappable points bar as My Reports: "40 / 50 to Civic Scout · 10 to go" with what the next level needs. Sentinels see "Highest citizen level reached." Staff see "City staff level. Set by an admin." because staff levels are never earned with points.
- **What you can do:** a plain list from `levelPrivileges()`:

| Level | What the list says |
|---|---|
| 1 Commuter Observer | Browse the map and ask Radar AI; 3 reports a day; sign in with Google to vote |
| 2 Civic Scout | 10 reports a day; vote within 200 m, counts 1 |
| 3 Neighborhood Sentinel | Unlimited reports; votes count 2; flag spam or duplicates; pick a focus badge |
| 4 Municipal Dispatcher | Unlimited reports, votes count 2; Dispatch tools (start work, crews, resolve, correct AI ratings); restore quarantined reports |
| 5 System Administrator | Everything Level 4 has, plus user management, analytics, and purging spam |

  An extra line appears if an admin turned off your daily limit.
- **How points work:** "You earn 10 points for each report, and 10 more when the city resolves it."

**Why:** before 20 Nov this view said only "Your account is linked", so the "Level details" button showed no details. The list mirrors the real limits in `report_limit_policy.dart`, `vote_policy.dart`, and `firestore.rules`. If you change a limit there, update `levelPrivileges()` too.

---

## 12. Dispatch tab (staff only)

Visible when your profile role is exactly `ADMIN` or `DISPATCHER`. **Everything here is also enforced by the rules**, so hiding a button never replaces security.

Sub-tabs: **Queue** and **Quarantine** for all staff. **Users** and **Analytics** only for ADMIN. Each sub-tab shows a live count pill for the work waiting in it (since 27 Nov): open tickets, quarantined reports, Warned/Suspended/Banned users, and Analytics alerts. The Dispatch tab itself shows their total (section 3.2). Counts, profiles, and analytics now stream live (since 23 Nov), so they update without pulling down.

### 12.1 Queue
- Four blocks: Active high, In progress, Resolved, Quarantined. The first two count what is currently open; Resolved and Quarantined come from separate count queries, so they show "-" until loaded.
- **Urgent banner (since 27 Nov):** "1 High-risk report is waiting for a crew to start work." (or "N High-risk reports…") whenever High tickets are still Active (work not started), so the most dangerous tickets are not missed while scrolling.
- **Search (since 26 Nov):** "Search queue: HZD id, category, crew, summary", with a clear button.
- Risk filter chips: All, High, Medium, Low; and status chips with counts (Active, In progress).
- Order: High first, then Medium, then Low; oldest first inside each level, so the longest-waiting urgent ticket is on top.
- Each **ticket** shows category/risk, status, HZD number, AI summary, coordinates, time (PHT), net votes, and the crew.
- **Reported by** (since 22 Nov): "Reported by [name] · [level] · [status if not Active]". Without a saved name it says "Guest" or "Name not set yet", never an id. Tapping it opens the user page (section 12.3); dispatchers see that page read-only, because only admins manage accounts. Staff can already read profiles under the rules, so no new access was added.
- **Start work** (Active tickets): asks for a crew name (can be left empty), then sets IN_PROGRESS. **Resolve** (In-progress tickets): asks for a required note (max 300 characters), sets RESOLVED, and credits the reporter +10 CTP in the same write. The status can only move forward one step: Active, In progress, Resolved. There is no skip and no reopen.
- **Crew** edits the crew name (max 60 characters). **Override AI** lets staff correct category and risk when the AI got it wrong.
- **Quick picks (since 26 Nov):** the crew box offers "DPWH Patch Crew", "City Engineering Team", and "DRRMO Response Unit"; the resolve box offers "Patched by City Engineering Team", "Cleared obstruction and reopened lane", and "Electrical line secured by utility crew". Tapping one fills the field, which you can still edit. This saves typing on a phone and keeps crew names consistent for the transparency log.
- Verified tickets (net votes +3 or more) carry a green Verified pill, so staff can see which reports the community confirmed.
- Resolved tickets leave the queue because the query lists only open statuses. Quarantined tickets are filtered out of this list and handled in the Quarantine tab.
- Buttons grey out for a ticket while its change is being saved.

### 12.2 Quarantine
- The heading reads "Quarantined reports (n)". The storage meter moved to Analytics on 23 Nov (it was shown twice).
- **Each card (since 26 Nov)** shows a photo preview, risk and category pills, the vote total, the AI summary, the reporter's note, and the same "Reported by" line as the Queue, so staff can judge a report without opening it. **Restore and verify** puts it back on the public map. **Permanently purge** (admins only, with a confirmation) deletes the report, its photo, and its votes for good.
- Restore and purge also write the transparency log ("Restored by a moderator" / "Removed as spam"). The purge record stays public, so the community can see spam was removed. It never names the reporter.
- A purge also adds 1 to the reporter's `reportsRemoved` in the same transaction. The rules accept it only from an admin, only +1, and only when that user's quarantined report exists before the write and is gone after it, so each removal counts once.
- **Sync transparency log** (admins): adds entries for reports resolved or quarantined before the log existed, in small batches. Running it again adds nothing and says "The transparency log is up to date."

### 12.3 Users (admin)
**The list:** a search box ("Search by name"), filter chips with counts (**All**, **Staff**, **Warned**, **Suspended / Banned**, since 26 Nov), then one row per user with initials, the name, and the role (level title). Your own row ends with "(you)". Nothing else is on the row, so the list scans quickly.

**Highlighted users (since 27 Nov):** a user who is Warned, Suspended, or Banned is marked with a coloured badge on their row (amber for Warned, red for Suspended or Banned). Since 4 Dec the Users and Analytics sub-tabs carry no count badge, and flagged users no longer add to the Dispatch tab count; only Queue and Quarantine, which list work to act on, are counted. This keeps restricted accounts in view so the admin can follow up, for example when a suspension ends.

**Names:** a saved name always shows. Without one, the row says "Guest" for Level 1 and "Name not set yet" for everyone else. It never shows "Unnamed user" or a raw uid. A Google user who has no name gets the "Your name" box the next time they open the app, and their real name then appears here.

**Tap a row** to open the user page (`UserDetailScreen`):
- the photo (staff can read `avatars/{uid}`), name, role, and a status badge (red-orange for Suspended or Banned, amber for Warned),
- trust points, reports, resolved, accuracy, and the suspension end time, under a **Report history** heading,
- **Quarantined now** and **Removed as spam** (since 22 Nov). Quarantined now is counted live from the user's reports that are hidden and not resolved (two equality-only count queries, so no extra index). Removed as spam is the `reportsRemoved` counter (section 12.2),
- a **Suggested:** box from the moderation guideline in `docs/STAFF_SETUP.md`: 0 or 1 quarantined or removed means "No action"; 2 or more on an Active account "Warn"; 3 or more on a Warned account "Suspend for 7 days"; 5 or more after a suspension "Consider a ban". It moves one step at a time, and restored or resolved reports never count. It is only a hint: the app never changes an account by itself. Pull down to recount,
- **Actions:** Role, Account status (Active, Warned, Suspended, Banned), and the **No daily report limit (emergencies)** switch. Suspending asks for 1, 3, 7, or 30 days.

Each change shows a green "Role saved." / "Status saved." / "Limit setting saved." or a red error. The page follows the live user list, so the new values appear as soon as Firestore saves them.

**Your own page** shows the red "You cannot change your own account." and the actions are greyed out. That prevents an admin from locking themselves out; the rules enforce the same thing.

A suspended or banned user can no longer file reports; this is enforced by the rules.

### 12.4 Analytics (admin)
Computed on the phone from the newest 500 reports: resolution rate, mean time to resolve, totals, active by risk, in progress, resolved today, quarantined, category share bar, top 1 km hotspot cells (geohash), AI health (share classified by Radar AI vs offline), and the storage meter (estimated photo storage against the free 1 GiB, and about how many more uploads fit). The hotspot and AI-triage count badges were removed in December; the numbers are in the cards themselves. Because it reads only the newest 500, numbers for a larger city would be partial; the footer says so.

---

## 13. Rules that apply everywhere

| Rule | Value | Where enforced |
|---|---|---|
| Daily reports | Level 1: 3, Level 2: 10, Level 3+: unlimited, or unlimited with an admin override | Rules (real), phone (early message) |
| Day boundary | Midnight in the Philippines (UTC+8) | Rules and `philippine_day.dart` |
| Vote distance | within 200 m | App, using your GPS |
| Vote weight | L1 none, L2 = 1, L3+ = 2 | Rules and phone |
| Verified | net votes >= +3 | Phone label |
| Quarantine | net votes <= -3, or a Sentinel flag | Voting transaction and rules |
| Photo | at most 150 KB JPEG | Phone compressor and rules |
| Note | 1 to 500 characters | Phone and rules |
| Pin shift | at most 100 m from GPS | App, using your GPS |
| Level 2 | 50 CTP or Google sign-in | Rules |
| Level 3 | 250 CTP and 85% of reports resolved | Rules |
| Staff | role DISPATCHER or ADMIN on the profile | Rules |
| Nearby alert | High risk, within 100 m, once per session | Phone |
| Display name | 1 to 40 characters, your own profile only | Rules and phone |
| Profile photo | at most 29 KB JPEG (40,000 Base64 characters); owner writes; owner and staff read | Rules and phone |
| Safe route clearance | at least 30 m from High and Medium hazards when possible | Proxy (and the phone's direct-router fallback) |
| Agreements | Privacy Policy, Terms, and Community Guidelines accepted once per account | Firestore `users/{uid}.legalAcceptedAt`, plus a copy on the device |
| Staff password | at least 8 characters; needs Email/Password enabled | Firebase Auth and phone |
| Transparency entry | only with the matching vote, flag, resolve, restore, or purge; copies category and risk; no deletes | Rules |
| Reporter credit | name only on resolved entries, only with `creditName` on, and equal to the saved name | Rules |
| Removed-as-spam count | +1 only in the admin purge of that user's quarantined report | Rules |
| Suggested moderation action | hint from quarantined + removed counts and account status; never applied automatically | Phone |
| Safe vs risky route | green when it stays 30 m or more from High/Medium hazards, red otherwise | Proxy and phone |
| Proxy access | valid Firebase ID token, per-user rate limit; on the hosted proxy, browser calls only from `ALLOWED_ORIGINS` | Proxy |

Why so much is in the rules: the project is on the Firebase Spark plan, which has no Cloud Functions, so there is no server code to trust. Firestore security rules are the only code the client cannot change.

---

## 14. Scenario table: "I did X and Y happened"

| You did | You see | Reason |
|---|---|---|
| Open the app with no internet | "Could not connect..." with Retry | Anonymous sign-in or profile load failed |
| Open the map with location off | Map on Mandaue, chip "GPS off · showing Mandaue City" | No fix, fallback centre |
| Tap Report hazard with location off | "Turn on location to file a report." | Wizard never uses the fallback |
| Take a 4 MB photo | Works, shows e.g. 98 KB | Resized to 1080 px and recompressed |
| Edit the note after seeing the AI result | Review runs again | The old result was cleared |
| Publish with the proxy off | Report published, result marked "Classified offline", later upgraded to "Classified by Radar AI" | Keyword fallback, then `ReportEnricher` on a later launch |
| Guest vote | Account sheet | Voting needs Level 2+ |
| Vote while 300 m away | "Voting opens within 200 m of the hazard." | Distance rule |
| Vote on your own report | "You cannot vote on your own report." | Ownership rule |
| Vote twice | Buttons disabled, or "You already voted on this report." | One vote per user per report |
| 3 users vote "Fixed or fake" (L2) | Report disappears from the map | netVotes -3 means QUARANTINED |
| Guest files 4th report today | Account sheet "you reached that today" | Limit 3 |
| Staff resolves your report | Report moves to Resolved, +10 CTP, City note appears | Resolve write credits CTP |
| Change role in console, stay on the same screen | Dispatch tab appears after tapping any tab or pulling to refresh | Profile reloads on tab switch |
| Dispatch tab missing for ADMIN | Role is not the exact string `ADMIN`, or you are signed in as a different uid | See section 15 |
| Tap Ask Radar AI | Sheet opens, replies slowly | Request goes phone, proxy, Groq |
| Ask when the proxy is off | "Radar AI is not reachable right now." | `ProxyException` |
| Pull down in My Reports | Spinner, then fresh numbers | Re-subscribe plus profile reload |
| Sign out of Google | You become a guest with 0 points | New anonymous uid. Sign in again to get the old data back |
| Phone shows only your own reports, web shows all | Red "Could not load hazards" with `failed-precondition` | Missing map index (fixed 20 Nov) |
| Phone: "Radar AI is not reachable", web works (local proxy) | Chat fails on the phone only; routes still work through the fallback | `adb reverse` link dropped. Run it again |
| Web: Radar AI fails with a CORS error in the browser console (hosted proxy) | Chat fails on the web only | The web app's origin is not in `ALLOWED_ORIGINS`. Add it and redeploy the Worker |
| Plan a route with the proxy down | A route still appears | `FallbackDetourService` asked the public OSRM router directly |
| Sign in with Google for the first time | "Before you continue" box, then the "Your name" box | Agreements are required for accounts |
| Reinstall the app and sign in again | The agreements box does not show again | Acceptance is saved on the account in Firestore |
| A new High hazard appears next to your route | "Hazard on your route — safer detour available." | Reroute check runs when hazards change |
| Type `high risk` in search | Map flies to the High pins | Word-start search on risk, status, category, id, summary |
| Route where every street passes a hazard | Route still drawn, panel says "Warning: passes within X m..." | No safer route exists within the detour limits |
| Sign in with Google | Green message, then the "Your name" box | Name is required for accounts |
| Pick a profile photo before republishing rules | Red "Could not save the photo" | `avatars/{uid}` rule not published yet |
| Tap Dark in Settings | Whole app turns dark; stays dark after restart | Saved `themeMode` |
| Admin taps a user row | User page with stats and actions | List shows name and role only |
| Use the staff form with your Gmail | Red "Wrong email or password." | No password on a Google account. Use "Set staff password" first |
| New code doesn't seem to show up | Old buttons and texts still visible | Press `R` (hot restart), not `r`. Restart the proxy for proxy changes |
| A vote takes a report to -3 | Green "…hidden from the map and sent to a moderator", pin disappears, entry in Report transparency | Vote transaction quarantines and logs it |
| Every vote or resolve fails after the 21 Nov update | Red "Could not…" messages | Rules not republished, so the transparency write is refused |
| Ask Radar AI "How many are in progress?" | A number that matches the map | Status summary sent with the question |
| Route over a hazard | Green safe line, semi-transparent red shortest line on top | Proxy returns both routes |

---

## 15. Things in the code that look like quirks (check these while testing)

These are not confirmed bugs. They are places where behaviour may surprise you or differ from the label. If you hit one, report it and I will decide with you whether to change it.

1. **"Restore and verify" does not verify.** The Quarantine button's label says it verifies, but `restore()` puts the report back with `netVotes` reset to 0 (documented in `moderation_repository.dart`). The restored report will not show "Verified hazard". Likely fix: rename the label to "Restore" (or set the votes to the threshold on purpose).
2. **Focus badge picker for staff.** The picker appears for any tier of 3 or above without a badge, which includes Dispatcher (4) and Admin (5). It may be unwanted for staff.
3. **Staff can vote with weight 2.** Weight is "tier 3 and above", so Dispatchers and Admins vote with the Sentinel weight. The Flag button is hidden for staff, but voting is not.
4. **Nearby alert is once per session.** Dismissing it, or restarting the app and walking away and back, behaves differently: dismissed ids are remembered only until the app process ends.
5. **Search and chip counts use only loaded pins (max 150).** In a busy area some hazards will not be found by search because they are not loaded.
6. **Search box is not cleared when filter chips change**, and chip counts ignore the search text. Both chips and search move the map, so combining them can jump the map twice.
7. **The Ask Radar AI button vanishes silently** if `PROXY_URL` is missing from `dart_defines.json` or a full restart was not done after editing it. Safe route stays, using the direct-router fallback.
8. **A stale editor buffer** can show red squiggles in `lib/main.dart` even though the file on disk is correct (it happened again on 20 Nov). Use **Ctrl+Shift+P > Revert File**, then **Dart: Restart Analysis Server**. Do not save that tab.
9. **Console steps still pending** if any of these happen: "The report was refused..." (rules not published), "Could not load hazards" or "Could not load your reports" (indexes), missing Dispatch tab (role string and tier number on the right user document), "Could not save the photo" (rules not republished after 20 Nov).
10. **Public OSM tiles and public OSRM** are development-only services and may rate-limit or slow down.
11. **The map stays light in dark mode.** Only the panels, sheets, and text around it turn dark. The tiles use the same off-white tint in both modes.
12. **Old accounts without a name** show "Name not set yet" to admins until that person opens the app and saves a name.
13. **Two names for one document.** The agreements box says "Terms of Use", Settings says "Terms of Service". They open the same text; pick one name.
14. **Focus badge picker and voting for staff** (items 2 and 3) are unchanged.
15. **Silent route fallback.** When the proxy refuses a route (for example after 6 routes in a minute), the app quietly uses the public router instead of saying so. Good for commuters, but it hides proxy problems while testing; check the proxy log.
16. **Agreements are per device.** Acceptance is not stored in Firestore, so there is no record of when an account accepted.

## 16. Colors, messages, and light/dark mode

### 16.1 Message colors
Every message that reports a result now has a color and an icon (`lib/ui/common/feedback.dart`):

| Kind | Look | Examples |
|---|---|---|
| Success | Deep green `#256446`, off-white text, check icon | "Vote recorded.", "Report sent. Thank you.", "Name saved.", "Staff access is on." |
| Error or blocked | Red `#E73213`, black text, warning icon | "Could not load hazards", "Voting opens within 200 m", "Wrong email or password.", "No matching hazards on the map." |

They appear in two forms. Pop-up messages at the bottom of the screen use `showSuccess` / `showError`. Inline blocks under a button or form use `FeedbackMessage`. Both use the same fixed colors in light and dark mode, and both can be dismissed (since 24 Nov). The icon carries the same meaning for people who can't tell green from red.

**Why these colors:** green is darker than the Low-risk pin green so off-white text stays readable (about 5.6:1 contrast). Red with black text matches the High-risk color rule (about 4.9:1). Neutral texts such as "No open tickets. The streets are clear." stay plain because they are neither success nor failure.

### 16.2 Light and dark mode
- **Light (default):** off-white background `#F3F7FA`, navy ink text `#111925`, sage panels `#D5E1E0`, and navy main buttons with off-white text.
- **Dark:** navy background `#0F131E`, off-white text, dark blue-grey panels `#1D2836`, and off-white main buttons with navy text. Risk colors, pins, and message colors are the same in both modes.
- **Shapes (since 24 Nov):** rounded corners (10, 14, and 20 px; 24 px on the top of bottom sheets), thin outlines, and smooth transitions. Still no shadows or gradients. Status and risk labels are borderless soft-tinted pills (since 3 Dec). Map pins and avatars are round.
- **Logo (since 24 Nov):** a light and a dark version, drawn in code (`app_logo.dart`), in the top bar and on the splash.
- Text on the colored risk badges (Low, Medium, In progress) keeps its fixed color, so it stays readable on those fills.
- The splash screen does not change.

**How it works:** colors that change with the mode come from `AppPalette` (read as `context.palette.paper / ink / sage`). Colors that never change stay in `AppColors`. If a screen ever shows dark text on the dark background, it is a spot that still uses a fixed `AppColors.ink`. Report the screen.

## 17. Change log: what was fixed on 20 to 22 Nov 2026

| Commit | What changed |
|---|---|
| `479ee54` | Safe route avoids hazards (40 m clearance, detours around the blocking hazard, honest warning). Search and chips move the map. Map load error shows the real error in debug. |
| `587030a` | Rules test for the map query for guests, Google users, and admins. |
| `1834d56` | `firestore.indexes.json` records the two indexes. Copyable debug error under the map label. |
| (console) | The two composite indexes were created. This fixed "phone shows only my reports". |
| `35325a4` | Search matches risk, status, verified, and summary words, in any case and order. |
| `ccc18a8` | Route timeout raised to 30 s; clear messages for too many requests and timeouts. Phone failure was the dropped `adb reverse` link. |
| `ee4acb3` | Light/dark mode, colored messages, name prompt, profile photo, name and photo in the top bar and Settings, staff password for Google admins, user list plus user page. Rules: `avatars/{uid}`. |
| `b35080d` | Removed "Sign in with Google" from City staff. |
| `db7f817` | "Level details" now shows points, progress, and what your level can do. |
| `285774e` | Vote outcomes: green "Vote recorded.", "Verified…", or the quarantine message right after a vote. |
| `5c41571` | Public transparency log (`transparency/{incidentId}`) written with each vote, flag, resolve, restore, and purge. |
| `18512dd` | Report transparency section in My Reports; admin Sync transparency log button. |
| `0784875` | Radar AI knows active, in progress, resolved, and quarantined reports; "Report status" quick prompt. |
| `70fca15` | Safe route drawn green; the shortest route drawn red when it passes a hazard; color key in the panel. |
| `1543083` | Queue and Quarantine cards show "Reported by [name] · [level]"; dispatchers get a read-only user page. |
| `a9f21d1` | User page: Report history (quarantined now, removed as spam) and a suggested moderation action. Rules: `reportsRemoved`. |
| `36a64c0` | Opt-in "Reported by" on resolved transparency entries; Settings switch. Rules: `creditName`, `reporterName`. |
| `9bdbdd8` (22 Nov) | Route clearance lowered from 40 m to 30 m; wider detour search; clearer warning; route panel moved under the filter chips. |
| `d741e25` (22 Nov) | Both route lines stay visible where they overlap: the red shortest line is drawn semi-transparent on top. |
| `ce1ae03` (23 Nov) | Turning on the name credit also adds it to already-resolved reports. **Rules changed: republish.** |
| `28c9bad`, `4eb988c` (23 Nov) | Lists are paged (5 per page). The duplicate storage meter left Quarantine; it stays on Analytics. |
| `dd01683`, `a260332`, `4d7165b`, `354ba0f` (23 Nov) | The map follows live GPS; the hazard stream reopens after a sign-out; profile, analytics, and tab counts stream live; Radar AI keeps the transparency log live. |
| `fd65f48`, `9965cd5`, `09381ee` (23 Nov) | Mode chips ask Radar AI at once; verified tallies and queue pills are green; account status shows in Settings and the warning banner has a close button. |
| `1406f6c`, `d254035`, `e63849f`, `27c0c00`, `68a2551` (24 Nov) | New logo and palette (navy, off-white, sage); rounded corners and smooth transitions; avatar-only top bar; round avatars; dismissible messages; Ask Radar AI moved under the chips; red Sign out button. |
| `f8667d9` … `e16be63` (25 Nov) | Map performance: one tint for the whole tile layer, bounded tile loading, remembered clusters, faster search, rotation lock, animated camera. |
| `cd22b17`, `4e1d1a2`, `dcd8bac` (26 Nov) | Report photos from the gallery too; full-screen photo with pinch zoom and a copy-reference button; copy reply and a moving status indicator in Radar AI. |
| `403e398`, `6886026`, `7663a0b`, `9ee8137`, `7aa68e1`, `016f44c`, `2d23761` (26 Nov) | My Reports cards open the hazard sheet and show time and crew; searches in My Reports, transparency, and the Queue; Quarantine photo previews; User filters; daily allowance in Settings; crew and note quick picks; password show/hide. |
| `f8407c6` … `62ead85` (27 Nov) | Count badges on the bottom tabs, Dispatch sub-tabs, Users, and Analytics; Updated and New pills; urgent High-risk banner in the Queue. |
| `ceca46a`, `1fdecd8` (3 Dec) | Smoother recenter; GPS ring and zoom buttons removed; reroute suggestion; safe route falls back to the public router; the app refreshes an expired sign-in token once. |
| `acbb186`, `7329ae4`, `5e9fc8b`, `7c79ff8` (3 Dec) | Settings in grouped cards with Theme switch, policy, Feedback, and About sheets; agreements box after sign-in; soft-tinted pills; lifting drop-pin in the wizard; Dispatch badges over the tab. |
| `f573d32` (4 Dec) | The proxy can run on Cloudflare Workers (`proxy/src/worker.js`, `wrangler.toml`) next to the local Express server. |

Test counts at `f573d32`: Flutter 236, proxy 54 (Express and Worker), rules 95.
