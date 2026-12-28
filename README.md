# MediAssist

MediAssist is a Flutter health assistant app for Android (and iOS). It helps a user check symptoms, scan a prescription, keep medicine reminders, book doctor appointments, and carry an emergency Medical ID card.

The app uses Firebase for login and data storage. AI features call two small Python services hosted on Railway.

---

## Table of Contents

- [Features](#features)
- [Tech Stack](#tech-stack)
- [Project Structure](#project-structure)
- [Backend Services](#backend-services)
- [Download the App (APK)](#download-the-app-apk)
- [Getting Started](#getting-started)
- [Build the APK Locally](#build-the-apk-locally)
- [GitHub Actions (Automatic APK Build)](#github-actions-automatic-apk-build)
- [How to Create a New Release](#how-to-create-a-new-release)
- [Tests](#tests)
- [App Permissions](#app-permissions)
- [Known Notes and Limits](#known-notes-and-limits)

---

## Features

### 1. Login and Profile
- Email and password sign-up and login with Firebase Authentication.
- Two roles: **Patient** and **Doctor**.
- Patient profile with name, age, gender, avatar, and health details.
- Doctor profile with specialization, experience, and consultation details.

### 2. Symptom Checker
- Pick symptoms from a searchable catalog of common symptoms.
- Shows a short description of the picked symptom and asks the user to choose the specific symptom.
- Runs an **on-device TensorFlow Lite model** (`assets/models/model.tflite`) to predict a likely disease. The prediction is made on the phone, without sending symptoms to a server.
- If the on-device model is not sure enough, the app asks the **Symptiq** service for a second opinion.
- The result screen shows the predicted condition, a short description, and next steps.
- The result screen does not show which model or service gave the answer.
- The prediction is not a medical diagnosis. It only gives general information.

### 3. Prescription Scanner (OCR)
- Take a photo or pick an image of a prescription.
- The image is sent to the **MediAssist OCR** service.
- The service reads the image and returns the medicine names it finds.
- The user can review the parsed medicines and save them to the medicine list.

### 4. Medicine Reminders
- Add a medicine with name, dose, frequency, and reminder times.
- Reminders are saved in Firestore and scheduled as local notifications.
- Notifications work after a reboot or an app update: the app restores the alarms when it starts.
- The user can turn reminder time rules on or off. A reminder is not blocked by the strict rule.
- Delete a medicine and its reminders are removed from the reminder list and the home screen.
- The home screen shows today's medicines and the next doses.

### 5. Appointments
- List of doctors with specialization, rating, and details.
- Book an appointment with a date and time.
- Appointment history for the patient.
- A doctor dashboard shows appointments for the doctor role.

### 6. Emergency and Medical ID
- An emergency screen with an SOS call button and a **Medical ID card**.
- The card shows the user's name, blood group, allergies, conditions, and emergency contact.
- The card can be shared in two ways:
  - **Share as Text**: sends the details as a text message.
  - **Share ID Card Image**: saves the card as a PNG image and shares it together with the text.
- The card is drawn in the shape of a real ID card.

### 7. Light and Dark Theme
- Dark theme is the default.
- A **Settings** section in the Profile screen has a **Light mode** switch.
- The choice is saved in the user's Firestore profile and stays after the app restarts.

### 8. Notifications
- Local notifications for medicine reminders.
- Firestore-backed in-app notification list.
- Reminder jobs are restored at app start, after reboot, and after a timezone change.

---

## Tech Stack

| Part | Tool / Package |
|------|----------------|
| App framework | Flutter 3.44.4 (Dart 3.12.2) |
| State / data | Firebase (Authentication, Cloud Firestore) |
| On-device ML | `tflite_flutter` with a TensorFlow Lite model |
| OCR + Symptiq API calls | `http` |
| Local notifications | `flutter_local_notifications`, `timezone`, `flutter_timezone` |
| Sharing and phone calls | `share_plus`, `url_launcher` |
| Image picking | `image_picker` |
| Fonts | `google_fonts` (Poppins) |
| Platform channel | Native Kotlin channel `mediassist/native` (share text, open dialer) |
| OCR backend | FastAPI + Python (Railway) |
| Symptiq backend | FastAPI + Python (Railway) |

---

## Project Structure

```
lib/
  main.dart                        App entry point, Firebase init, theme mode
  firebase_options.dart            Firebase project options (FlutterFire)
  constants/theme.dart             AppTheme.lightTheme and AppTheme.darkTheme
  theme/                           Older color and text style helpers
  models/                          Data models (prediction, medicine, reminder, doctor, ...)
  screens/
    splash_screen.dart
    login_screen.dart
    register_screen.dart
    role_selection_screen.dart
    main_navigation_screen.dart    Bottom navigation: Home, Appointments, Profile
    home_screen.dart               Dashboard: medicines, reminders, quick actions
    symptom_screen.dart            Symptom picker and prediction flow
    prediction_result_screen.dart  Disease result screen
    prescription_screen.dart       Pick or take a prescription photo
    prescription_result_screen.dart Parsed medicines list
    my_medicines_screen.dart       Medicine list and add/delete
    reminder_screen.dart           Reminder list and time settings
    appointment_screen.dart        Appointments tab
    doctor_screen.dart             Doctors list and booking entry
    doctor_list_screen.dart
    doctor_details_screen.dart
    book_appointment_screen.dart
    appointment_history_screen.dart
    doctor_dashboard_screen.dart   Doctor role view
    doctor_profile_setup_screen.dart
    profile_screen.dart            Profile, Settings (Light mode), logout
    profile_setup_screen.dart
    emergency_medical_id_screen.dart Emergency SOS and Medical ID card
    notification_screen.dart
  services/
    api_config.dart                Base URLs of the OCR and Symptiq services
    auth_service.dart
    user_service.dart
    firestore_service.dart
    medicine_service.dart
    medicine reminders: reminder_service.dart, reminder_schedule.dart
    notification_service.dart, firestore_notification_service.dart
    symptom_ai_service.dart        On-device TFLite prediction
    symptiq_service.dart           Symptiq API client
    prediction_policy.dart         When to ask Symptiq as a second opinion
    ocr_service.dart               OCR API client
    email_service.dart
    theme_service.dart             Saves and loads the theme choice
  widgets/                         Doctor card, rating dialog
assets/
  models/model.tflite              On-device symptom model
  data/                            Symptoms, labels, disease info, symptom catalog
  avatars/                         Profile avatars
  icon/app_icon.png                Launcher icon source
android/                           Android project, manifest, Kotlin MainActivity
ios/                               iOS project
test/                              Unit tests
.github/workflows/build-apk.yml    CI: builds the release APK
```

---

## Backend Services

The app talks to two Python services. Both are deployed on Railway and are separate repositories.

| Service | Purpose | URL (in `lib/services/api_config.dart`) | Source |
|---------|---------|------------------------------------------|--------|
| MediAssist OCR | Reads a prescription image and returns medicine lines | `https://mediassistbackend-production-5118109d.up.railway.app` | [mediassist_backend](https://github.com/Jayashankar369085/mediassist_backend) |
| Symptiq | Second-opinion symptom analysis using an LLM | `https://web-production-ae38416b.up.railway.app` | [symptiq](https://github.com/Jayashankar369085/symptiq) |

Notes:
- To change a backend address, edit `lib/services/api_config.dart`.
- Symptiq needs the environment variable `GROQ_API_KEY` on Railway. Without it, the service returns HTTP 503 and the app falls back to the on-device result.
- The backend folders on the local machine (`mediassist_backend/`, `symptiq/`, `mediassist_ai_tf/`) are separate projects. `mediassist_backend` is linked here as a submodule. Training code and datasets (`mediassist_ai_tf/`) stay local only.

---

## Download the App (APK)

A ready-to-install Android APK is built by GitHub Actions.

### One link for the latest APK

Share this single link:

**https://github.com/Jayashankar369085/MediAssist/releases/latest/download/MediAssist.apk**

It always downloads the APK from the newest release. The link does not change when a new version is released.

Install steps for the person who gets the link:
1. Open the link on an Android phone. The APK file downloads.
2. Open the downloaded file.
3. Allow installation from the browser or file manager when asked.
4. Open the MediAssist app.

The file is about 80 MB. It is signed with the debug key. It is fine for review and testing. For the Play Store, add a release signing key.

### Option 2: Manual download from Releases
1. Open the **Releases** page of this repository.
2. Open the latest release.
3. Download `MediAssist.apk` (or `MediAssist-<version>.apk`).
4. Open the file on an Android phone and allow installation from the browser or file manager when asked.

### Option 3: Actions artifacts
1. Open the **Actions** tab.
2. Pick the latest run of **Build Android APK**.
3. Download the **MediAssist-APK** artifact and unzip it.
4. Install the APK on an Android phone.

---

## Getting Started

### Prerequisites
- Flutter 3.44.4 (stable channel) and Dart 3.12.2
- Android Studio with Android SDK (for Android builds)
- Java 17 (used by the Android Gradle build)
- A Firebase project with Authentication (email/password) and Cloud Firestore

### Run from source

```bash
git clone https://github.com/Jayashankar369085/MediAssist.git
cd MediAssist
git submodule update --init --recursive   # optional: gets mediassist_backend
flutter pub get
flutter run
```

### Firebase setup
The Firebase config files are in the repo for project `mediassist-ae070`:
- `lib/firebase_options.dart`
- `android/app/google-services.json`
- `firebase.json`

To use your own Firebase project, run `flutterfire configure` and replace these files. Enable:
- Authentication -> Sign-in method -> Email/Password
- Cloud Firestore (start in test mode for local testing)

Firestore data is stored under:
- `users/{uid}`: profile, role, `themeMode` (`"light"` or `"dark"`)
- `medicines/{uid}/items/{medicineId}`: medicines and reminder times
- appointments, doctors, and notifications collections

---

## Build the APK Locally

```bash
flutter pub get
flutter build apk --release
```

The APK is written to:

```
build/app/outputs/flutter-apk/app-release.apk
```

Install it on a connected device:

```bash
flutter install --release
```

---

## GitHub Actions (Automatic APK Build)

The workflow is `.github/workflows/build-apk.yml`.

It runs when:
- a commit is pushed to `main`
- a tag that starts with `v` is pushed (for example `v1.0.0`)
- a maintainer starts it by hand from the **Actions** tab (**Run workflow**)

What it does:
1. Checks out the repo.
2. Installs Java 17 (Temurin).
3. Installs Flutter 3.44.4 (stable).
4. Runs `flutter pub get` and `flutter build apk --release`.
5. Uploads the APK as an artifact named **MediAssist-APK**.
6. On a `v*` tag, it also creates a GitHub Release and attaches the APK as `MediAssist-<tag>.apk` and `MediAssist.apk`.

---

## How to Create a New Release

```bash
# 1. Update the version in pubspec.yaml, for example:
#    version: 1.0.1+2
# 2. Commit the change
git add pubspec.yaml
git commit -m "Bump version to 1.0.1"

# 3. Tag and push
git tag v1.0.1
git push origin HEAD:main
git push origin v1.0.1
```

After a few minutes, the APK appears under **Releases** as `MediAssist-v1.0.1.apk` and `MediAssist.apk`. The single link above then downloads the new file.

---

## Tests

```bash
flutter test
```

The tests cover:
- asset integrity (`test/asset_integrity_test.dart`)
- prediction policy (`test/prediction_policy_test.dart`)
- reminder model, schedule, and service (`test/reminder_*_test.dart`)
- symptom catalog (`test/symptom_catalog_test.dart`)

Note: three reminder tests still check the old strict time rule. They fail now because the app accepts a reminder time even when the last time has passed. Update or remove those checks before you use `flutter test` as a gate.

Static analysis:

```bash
flutter analyze
```

---

## App Permissions

| Permission | Why |
|------------|-----|
| `INTERNET` | Login, Firestore, OCR and Symptiq API calls |
| `POST_NOTIFICATIONS` | Medicine reminder notifications (Android 13+) |
| `SCHEDULE_EXACT_ALARM` | Remind at the exact time the user picks |
| `RECEIVE_BOOT_COMPLETED` | Restore reminders after a phone restart |

Camera and photo access are handled by the system picker (`image_picker`) when the user scans a prescription.

---

## Known Notes and Limits

- The prediction and OCR features give general information. They are not a medical diagnosis.
- Symptiq needs `GROQ_API_KEY` set on Railway. Without it, the app uses the on-device model only.
- The OCR service is a Python FastAPI app on Railway. The first request after a sleep can take a long time.
- Only the home, symptom, prediction result, and reminder screens fully use the light theme. Screens with fixed dark colors (login, register, role selection, profile setup, doctor dashboard, emergency) stay dark and readable in both modes.
- The release APK in CI uses the debug signing key.
- `google-services.json` and Firebase API keys in this repo are client keys for the MediAssist Firebase project. Protect your Firestore rules before any public use.

---

## License and Use

This project was built as a final academic project. Use it for learning and review. Add a license file if you plan to publish it.
