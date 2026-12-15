<div align="center">
  <img src="screenshots/icon.jpeg" alt="Mento Logo" width="110" />
  <h1>Mento — Smart Productivity & Digital Detox</h1>
  <p>
    <strong>Reclaim your focus.</strong> A native-enforced Android digital detox, smart task manager, and state-driven productivity companion built with Flutter & Kotlin.
  </p>

  <p>
    <img src="https://img.shields.io/badge/Flutter-3.x-02569B?style=for-the-badge&logo=flutter&logoColor=white" alt="Flutter" />
    <img src="https://img.shields.io/badge/Kotlin-Native_Android-7F52FF?style=for-the-badge&logo=kotlin&logoColor=white" alt="Kotlin" />
    <img src="https://img.shields.io/badge/Platform-Android_11%2B-3DDC84?style=for-the-badge&logo=android&logoColor=white" alt="Android" />
  </p>
</div>

---

## ✨ Key Features

- **🛡️ Native Android Detox & Whitelist Engine (`Kotlin`):**
  - Real-time foreground app monitoring via `UsageStatsManager` and `AccessibilityService` with `BOOT_COMPLETED` persistence.
  - **Functional App Whitelisting:** Launch essential tools (calculator, notes, dictionaries) seamlessly during active focus sessions without breaking the lock.
- **🧮 Calculus Emergency Exit:**
  - Prevents impulsive quitting by requiring users to solve a dynamically generated calculus problem, complete with progressive cooldown penalties for wrong answers.
- **⏱️ Flexible Focus Lock:**
  - Supports custom focus durations from **1 minute up to 6 months**, quick presets, and controlled mid-session breaks.
- **✅ Smart Tasks & Daily Streaks:**
  - Organize daily tasks with time blocks, track completion progress, and build consecutive focus streaks.
- **🎭 State-Driven Mento Companion:**
  - Interactive vector mascot with 4 reactive moods (`Idle`, `Focus`, `Celebrate`, and `Overdue` alerts) driven live by pending tasks and active sessions.
- **🌗 Obsidian UI & Bilingual Support:**
  - High-contrast **Obsidian Dark** and **Light** themes with instant **Arabic (RTL)** and **English (LTR)** switching.

---

## 📱 App Preview

| Deep Focus Timer | Smart Tasks | Focus Shield & Analytics |
| :---: | :---: | :---: |
| <img src="screenshots/focus.jpeg" width="250" alt="Deep Focus Screen" /> | <img src="screenshots/tasks.jpeg" width="250" alt="Smart Tasks Screen" /> | <img src="screenshots/shield.jpeg" width="250" alt="Focus Shield Screen" /> |

---

## 🏗️ Project Architecture

```text
Mento-v0/
├── android/app/src/main/kotlin/   # Native DetoxBlockerService, BootReceiver & MethodChannel
├── lib/
│   ├── models/                    # Task, session, and app whitelist data models
│   ├── services/                  # Native MethodChannel bridge, Auth & Cloud Sync
│   ├── theme/                     # Obsidian Dark/Light themes & RTL/LTR typography
│   ├── widgets/                   # Hourglass Shield logo & MentoCompanion animations
│   └── screens/                   # Focus Lock, Smart Tasks, Shield, Auth & Settings
├── screenshots/                   # App icon & UI previews
└── pubspec.yaml
```

---

## 🚀 Getting Started

1. **Clone the repository:**
   ```bash
   git clone [https://github.com/omarmohamed80400-dot/Mento-v0.git](https://github.com/omarmohamed80400-dot/Mento-v0.git)
   cd Mento-v0
   ```
2. **Install dependencies:**
   ```bash
   flutter pub get
   ```
3. **Configure Firebase (Optional for Cloud Sync):**
   - Add your `google-services.json` inside `android/app/`.
4. **Run on an Android device:**
   ```bash
   flutter run
   ```
   *(Grant **Usage Access**, **Display Over Other Apps**, and **Notifications** permissions on first launch to activate the Focus Shield.)*