# ReelList: Movie & Series Watchlist App

A cross-platform Flutter application for organizing movies and series across **Want-to-Watch**, **Watching**, **Completed**, and **Owned** statuses, complete with Firebase Authentication, user-scoped Cloud Firestore persistence, custom Base64 images on the Firebase Spark plan, and local release-date reminders.

**Author:** Emily Ann R. Bernardo (BSIT3C)

---

## Features

- **Email/Password Authentication & Account Management:** Sign up, log in, switch accounts, log out, and permanently delete an account (with re-authentication when needed and cleanup of user Firestore documents).
- **User-Scoped Cloud Firestore Storage:** Data is isolated under `users/{uid}/watchlist_entries` and `users/{uid}/watch_history`, protected by Firestore Security Rules (`request.auth != null && request.auth.uid == userId`) with real-time updates and offline caching.
- **TMDB Discovery, Title Details & Manual Entries:** Search and browse movies and series via the TMDB API, view full title details (release date, synopsis, ratings, notes, tags, and watch info), or add custom manual entries.
- **Spark-Plan Image Storage (Base64):** Profile avatars (`photoBase64`) and manual entry posters (`posterBase64`) are compressed and stored as Base64 strings inside Firestore documents without requiring Firebase Cloud Storage billing.
- **Local Release-Date Reminders:** Schedule timezone-aware device notifications using `flutter_local_notifications`, `timezone`, and `flutter_timezone` on mobile while persisting reminder state in Firestore.

---

## Tech Stack

- **Frontend:** Flutter & Dart (Android, iOS, and Web)
- **Authentication & Database:** Firebase Authentication & Cloud Firestore
- **Media Metadata:** TMDB API
- **Notifications:** `flutter_local_notifications`, `timezone`, `flutter_timezone`

---

## Setup & Running Locally

### 1. Install Dependencies
```bash
flutter pub get