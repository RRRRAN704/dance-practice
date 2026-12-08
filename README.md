<img src="docs/icon.png" width="96" alt="Danzie app icon: a yellow star dancing in headphones">

# Danzie

Danzie is an iOS app for learning choreography from videos. Slow the video down, mirror it, loop the tricky eight counts, hear the beat counted for you, and keep track of how much you practise, with an optional account that syncs your rooms and practice history across devices through a Spring Boot backend running on AWS.

[![Backend](https://github.com/RRRRAN704/dance-practice/actions/workflows/backend.yml/badge.svg)](https://github.com/RRRRAN704/dance-practice/actions/workflows/backend.yml)
![iOS 17+](https://img.shields.io/badge/iOS-17%2B-black)
![Swift](https://img.shields.io/badge/SwiftUI-SwiftData-F05138)
![Java 21](https://img.shields.io/badge/Java%2021-Spring%20Boot%203.5-6DB33F)

**Live API:** <https://dance-api.flowbiterp.site/swagger-ui/index.html>

<p>
  <img src="docs/screenshots/player-loop.png" width="200" alt="Player: an A-B loop on the thumbnail timeline at 0.8x">
  <img src="docs/screenshots/player-count.png" width="200" alt="Player: the beat count showing 4 of 8 over the video">
  <img src="docs/screenshots/player-mirror.png" width="200" alt="Player: mirrored video at 1.35x">
</p>
<sub>Demo video: <a href="https://www.pexels.com/video/a-man-dancing-while-on-headphones-8628515/">Pexels</a> (free to use under the Pexels licence).</sub>

<p>
  <img src="docs/screenshots/home.png" width="200" alt="Home tab: today, this week and streak, with recent rooms">
  <img src="docs/screenshots/rooms.png" width="200" alt="Rooms tab: practice rooms filtered by genre">
  <img src="docs/screenshots/stats.png" width="200" alt="Stats tab: totals, streaks and a 7-day trend chart">
  <img src="docs/screenshots/stats-dark.png" width="200" alt="Stats tab in dark mode">
</p>

## Highlights

- **Offline-first sync** in a single endpoint: a Postgres sequence as the cursor (device clocks never decide what's new), a per-user row lock, last-write-wins with tombstones, and device-generated ids so retries are harmless.
- **Auth that holds up on the open internet:** short-lived JWTs, rotating refresh tokens stored hashed with reuse detection, and token-bucket rate limiting per IP and per account.
- **Production on AWS, deployed by CI** with no long-lived credentials (GitHub OIDC → an AWS role → SSM), health-checked deploys with automatic rollback, and daily S3 backups with a restore drill.
- **About 160 tests:** backend integration tests against a real Postgres (Testcontainers), and iOS unit tests for all the pure logic.
- **iOS with no third-party dependencies:** the tempo is fitted to the user's taps by least squares, and the click track is mixed into the video with `AVMutableComposition` so it stays in sync at any speed.

## Features

**Player** (the core of the app)
- Playback speed from 0.25x to 2.0x, set when the finger lifts so the video never stalls mid-drag
- One-tap mirroring, so you can follow a dancer facing you
- A-B loops with draggable markers on a thumbnail timeline
- Fullscreen that follows the video's orientation, with auto-hiding controls; rotate the phone to enter or leave

**Beat count** (instead of a plain metronome, which never lines up with the music in the video)
- Tap along with the music a few times and the app works out the tempo and where each "1" falls
- The count (1 to 8) shows over the video, and a click plays on every beat, with a higher click on each "1"
- Counted in segments, for studio videos with talking, pauses and restarts: start a new count where the music restarts, stop it where the music stops
- Stays on the beat at any speed and through seeks and A-B loops
- Long songs stay in time: tapping along again later fine-tunes the tempo using both sets of taps

**Practice tracking**
- One practice room per video, with artist, genre and notes
- Counts only the time the video is actually playing
- Home: today, this week and the current streak. Stats: trend chart, 12-week heatmap and time per genre (Swift Charts)

**Accounts and sync**
- Works fully offline as a guest; sign in to sync rooms and practice history between devices
- Each account gets its own local store; guest data can be imported into an account without duplicates
- Videos stay on the device (only metadata syncs); a synced room on a new device asks you to pick the video again
- In-app account deletion removes the cloud data and the local copy

**Polish**
- English and Simplified Chinese, following the device language
- Light and dark mode; chart colours checked for colour-vision deficiencies

## Architecture

```mermaid
flowchart LR
    subgraph phone["iPhone"]
        views["SwiftUI views"] --> vms["View models"]
        vms --> engine["PlayerEngine<br/>(AVPlayer)"]
        vms --> store[("SwiftData<br/>one store per account")]
        sync["SyncService"] --> store
        files[("Video files<br/>(never uploaded)")]
    end

    subgraph ec2["AWS EC2 · Docker Compose"]
        caddy["Caddy<br/>automatic HTTPS"] --> api["Spring Boot API"]
        api --> db[("PostgreSQL")]
    end

    sync -->|"HTTPS · JSON · JWT"| caddy

    gha["GitHub Actions"] -->|"push image"| ghcr[("GHCR")]
    gha -->|"OIDC role → SSM command"| ec2
    ec2 -->|"pull image"| ghcr
```

### iOS
- **Layers kept apart:** views only render state; view models own the logic; `PlayerEngine` wraps AVFoundation; storage and networking sit behind small types. The player doesn't know about SwiftData: it reports practice time through a callback, and the screen that hosts it saves the session.
- **Pure, tested logic:** practice timing, streak and stats maths, A-B loop rules, beat counting and the sync merge are plain functions with unit tests.
- **Beat count on the video's clock:** taps are recorded in video time, not wall-clock time, so tapping along at 0.5x gives the same tempo as at 1x. A least-squares line through the taps gives the tempo and the first "1". The clicks are written to an audio file and mixed into the video as an extra track with `AVMutableComposition`, so they slow down, seek and loop together with the music, with no syncing code at all.
- **No third-party dependencies:** SwiftUI, SwiftData, AVFoundation, Swift Charts, Keychain and URLSession only.
- **Localisation:** English source strings in code, translations in a String Catalog. Shared components take `LocalizedStringResource` so labels passed into them are still translated, and dates and weekday names come from the user's locale.

### Backend
- **Java 21, Spring Boot 3.5, PostgreSQL 16**, with Flyway migrations and Spring Data JPA, plus JdbcTemplate for the stats SQL.
- **Auth:** short-lived JWT access tokens and rotating refresh tokens, stored hashed. Reusing an old refresh token is treated as theft and signs the user out everywhere.
- **Rate limiting** on sign-in, sign-up and token refresh, with no extra library: an in-memory token bucket per client IP, plus one per email address on sign-in so a password can't be guessed from many IPs at once. Over the limit the API answers `429` with `Retry-After`, and the app shows how long to wait.
  - Buckets are immutable values swapped with `ConcurrentHashMap.compute`, so concurrent requests can't both take the last token; buckets that have refilled are cleaned up every 10 minutes.
  - The client IP comes from `X-Forwarded-For`, which Caddy overwrites with the real address, so a spoofed header can't dodge the limit.
- **Sync in one endpoint:** a device pushes its changes and pulls everything newer than its cursor in a single transaction.
  - The cursor comes from a Postgres sequence, so device clocks never decide what's new.
  - A per-user row lock stops a slow sync from committing behind a cursor that has already moved on.
  - Rooms are last-write-wins; deletions are permanent tombstones.
  - Ids are generated on the device, so a retried request is harmless.
- **Errors** follow RFC 9457 (`application/problem+json`).
- **Integration tests run against a real Postgres** in Testcontainers.

More detail: [backend/README.md](backend/README.md).

### Deployment
- A multi-stage Dockerfile builds the API (JDK to compile, JRE-only image running as a non-root user).
- One EC2 instance runs Caddy, the API and Postgres with Docker Compose. Only Caddy is reachable from outside, and secrets live in a server-side `.env` that never enters git.
- Every push to `main` that touches the backend: run the tests, build and push the image to GHCR, then deploy.
  - **No long-lived credentials.** GitHub's OIDC token is exchanged for an AWS role that can only send commands to that one instance, and only from this repository's `main` branch. The server pulls the image with the job's own short-lived token.
  - **SSH stays closed to the internet**; the deploy goes through AWS Systems Manager.
  - **Automatic rollback:** the deploy waits for the new container's health check and switches back to the previous image if it fails.
- **Daily database backups** ([`backup.sh`](backend/deploy/backup.sh)): cron runs `pg_dump` at 03:00 UTC, checks the dump is readable, keeps 7 days on the server and uploads it to S3.
  - The server's role can put and read backups but **not delete them**, and the bucket is versioned, so a compromised server can't destroy the history. A lifecycle rule expires backups after 30 days.
  - **Restore drill** ([`restore-drill.sh`](backend/deploy/restore-drill.sh)): restores the newest S3 backup into a throwaway Postgres container and compares every table's row count with production.

## Repository layout

```
ios/DancePractice/          Xcode project
  DancePractice/
    Features/               Screens: Home, Rooms, Player, Stats, Profile, Account
    Player/                 PlayerEngine (AVFoundation), PracticeTimer, thumbnails
    Models/                 SwiftData models
    Storage/  Sync/         Per-account stores, guest import, sync client
    Networking/  Account/   API client, Keychain, sign-in
    Shared/                 Theme, reusable components, stats maths, formatting
    Localizable.xcstrings   English + Simplified Chinese
backend/                    Spring Boot API, Dockerfile, deploy/ (production compose + Caddy)
.github/workflows/          CI/CD
```

## Running it locally

**Backend** (needs Docker; JDK 21 only if you run it outside Docker):

```bash
cd backend
docker compose --profile full up -d --build    # Postgres + API on http://localhost:8080
# or, for development: docker compose up -d && ./mvnw spring-boot:run
./mvnw verify                                  # tests, using Testcontainers
```

**iOS** (Xcode 16+, iOS 17+ simulator): open `ios/DancePractice/DancePractice.xcodeproj` and run. Debug builds talk to `localhost:8080`; add the launch argument `-productionAPI` to use the live server instead. In Debug builds, `-sampleData` starts with an in-memory store full of demo rooms and sessions.

## Tests

- **iOS:** about 120 unit tests (Swift Testing) for timing, stats, loops, beat counting and the click track, formatting, sync merging and SwiftData behaviour.
- **Backend:** about 40 tests (JUnit 5): integration tests against Testcontainers covering auth, rate limits, sync conflicts, ownership checks and stats SQL, plus unit tests for the token bucket on a hand-moved clock (including a 16-thread race). CI runs them on every change.

## Roadmap

- Email verification and password reset
- A-B loops that snap to whole eights, and a "5, 6, 7, 8" count-in before each loop
- Record yourself and compare side by side with the original
- Optional video upload to S3 with presigned URLs
