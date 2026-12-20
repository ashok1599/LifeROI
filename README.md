# LifeROI

**LifeROI** is a privacy-first, passive personal time auditor. It quietly observes where you spend your time in the real world and turns raw movement into clear answers about your habits, energy, and life ROI—without manual timers.

## Core V1.0 Features

1. **Quietly Log Your Day (Zero Manual Effort)**
   - **Stay-Point Detection**: Automatically detects when you stop moving for `>10 minutes` within a `~50m` radius and records start time, end time, and duration.
   - **Transit Leg Tracking**: Measures distance and time spent moving between stops using Haversine math and speed thresholds (no Google Maps API required).
   - **On-Device SQLite Storage**: All raw GPS pings, stay points, transit legs, and mood check-ins remain strictly on-device.

2. **Turn Coordinates Into Meaning**
   - **5 Core Buckets**: First visit to a new spot prompts a one-time tag into `Home`, `Work / Client`, `Fitness`, `Third Place / Social`, or `Errands`. Future visits auto-tag within radius.
   - **Local Calendar Fusion**: Read-only local OS calendar matching upgrades generic stops into specific context (e.g., `"Client Meeting — Acme Corp"`).
   - **Reverse Geocoding**: OS-native geocoding with OpenStreetMap Nominatim fallback.

3. **Capture How Your Time Actually Feels**
   - **1-Tap Mood Check-In**: Leaving a notable non-home stay (`>45 mins`) triggers a low-friction notification: *"How did that visit feel? [Energized] [Neutral] [Drained]"* plus an optional one-line note.

4. **Weekly "Life ROI" Mirror**
   - Shareable Weekly Digest Card summarizing time split across the 5 buckets, total transit hours & distance, and top Energizing vs. Draining places.

5. **Ask My Week (Gemini AI Insights)**
   - Natural-language query bar sending only a **coordinate-stripped JSON summary** of labeled stops and durations to Gemini.

6. **Optional OpenStreetMap View**
   - Lightweight `flutter_map` visual timeline with zero Google Maps billing.

## Microservices Architecture

LifeROI supports a **local-first + microservices** architecture: the Flutter mobile app continues to store and compute everything on-device in SQLite when offline, and syncs/delegates to a Node.js (TypeScript / Express) microservices backend when connected to the API Gateway.

```
Flutter App (SQLite offline fallback)
   │
   ▼
API Gateway (:8080)  ── rate limiting, CORS, optional X-API-Key, /health
   ├── /api/v1/location/*   ──▶ Location & Stay-Point Ingestion Service (:3001)
   ├── /api/v1/analytics/*  ──▶ Analytics & Weekly Digest Service (:3002)
   └── /api/v1/insights/*   ──▶ AI Insights Service (:3003, coordinate-stripped Gemini)
```

### Run Backend with Docker Compose

```bash
cp .env.example .env
docker compose up --build
```

### Run Backend Locally (Node.js)

```bash
cd services
npm install
npm run build
npm run dev:location &
npm run dev:analytics &
npm run dev:insights &
npm run dev:gateway &
```

## Getting Started (Flutter App)

```bash
flutter pub get
flutter test
flutter run
```

> **Note**: In Settings, you can paste your Gemini API key for **Ask My Week** and toggle **Demo Data** to explore a full week of realistic stay points, transit legs, and mood check-ins immediately.
