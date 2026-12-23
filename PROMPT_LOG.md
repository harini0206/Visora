# Visora — Development Prompt Log

- **Project Name**: Visora
- **Application Topic**: Visitor Log Management (Neighbourhood Visitor Records)
- **Target Platforms**: Android & Web
- **Framework**: Flutter & Dart (Material 3)
- **Package ID**: `com.visora.app`
- **Working Folder**: `Source-Code/`
- **Goal**: Develop Visora across 30+ separate, meaningful prompts.

> **Standing rules respected**:
> - No existing files overwritten without permission.
> - No keyloggers or monitoring software inspected or run.
> - No Git commits or pushes without explicit user approval.
> - All tool checks, outputs, and errors recorded accurately as observed.

---

## Prompt 1 — Initial Project Setup & Environment Audit

- **Date**: 2026-12-22 20:48 IST
- **Status**: Partial (Audit, documentation & theme plan complete; `flutter create` blocked because Flutter/Dart SDK and Android SDK are not installed yet)

### Objectives
1. Inspect existing project structure inside the workspace and `Source-Code/`.
2. Check Flutter, Dart, Git, and Android SDK installations.
3. Plan Material 3 premium Blue, Purple & White colour theme.
4. Plan Android & Web project setup with package name `com.visora.app`.
5. Initialize this prompt log (`PROMPT_LOG.md`).

### Environment Check Results (Actual)

| Tool / Component | Status | Actual Output / Location |
|---|---|---|
| Flutter SDK | MISSING | `flutter` not recognized (`CommandNotFoundException`); not found in `C:\flutter`, `C:\src\flutter`, `C:\tools\flutter`, `C:\Users\HARINI\flutter`, `C:\Users\HARINI\fvm` |
| Dart SDK | MISSING | `dart` not recognized (`CommandNotFoundException`) |
| Git | INSTALLED | `git version 2.56.1.windows.2` (`C:\Program Files\Git\cmd`) |
| Android Studio | INSTALLED | `C:\Program Files\Android\Android Studio` (build `AI-262.10968.63.2623.17261753`) |
| Android SDK | MISSING | User env var `ANDROID_HOME` is `C:\Users\HARINI\AppData\Local\Android\Sdk`, but the directory does not exist on disk. `adb` and `sdkmanager` not found in PATH |
| Java (JDK 21) | INSTALLED | `java version "21.0.9" 2025-10-21 LTS` (`C:\Program Files\Java\jdk-21\bin\java.exe`) |
| Google Chrome (Web target) | INSTALLED | `C:\Program Files\Google\Chrome\Application\chrome.exe` |

### Existing Workspace Structure Notes
- Repository root: `C:\Users\HARINI\Desktop\Visora\Visora`
- Branch: `main` (`origin`: `https://github.com/harini0206/Visora.git`, latest commit: `44ff926 Initial commit`)
- Pre-existing uncommitted changes (not modified in Prompt 1):
  - Modified: `.gitignore`, `README.md`, `Source-Code/README.md`
  - Untracked: `backend/` (Express + MongoDB API), `frontend/` (React + Vite web app)
- `Source-Code/` contains only `Source-Code/README.md` (no `pubspec.yaml`, `lib/`, `android/`, or `web/`). Left untouched to avoid overwriting without permission.
- `apk/` contains `README.md`; `assets/` contains `README.md` and `screenshots/.gitkeep`.
- `setup/` contains template files (no keylogger or monitoring scripts were inspected or executed).

### Planned Material 3 Colour Theme (Blue, Purple & White)

| Token / Role | Hex | Usage |
|---|---|---|
| Primary (Royal Blue) | `#2563EB` | Primary buttons, active navigation, links, key actions |
| On Primary | `#FFFFFF` | Text and icons on primary surfaces |
| Primary Container | `#DBEAFE` | Active chips, soft highlights, subtle badges |
| On Primary Container | `#1E3A8A` | Text/icons inside primary container |
| Secondary (Indigo Purple) | `#7C3AED` | Accents, FAB highlight gradients, secondary actions |
| On Secondary | `#FFFFFF` | Text/icons on secondary surfaces |
| Secondary Container | `#EDE9FE` | Category pills, soft accent cards, approval badges |
| On Secondary Container | `#4C1D95` | Text/icons inside secondary container |
| Tertiary (Deep Violet-Blue) | `#4F46E5` | Gradients, charts, active status indicators |
| Background / Surface (White) | `#FFFFFF` | Primary clean canvas |
| Surface Variant / Tinted | `#F5F7FF` | Cards, input fills, grouped list backgrounds |
| Outline / Border | `#E2E8F0` | Dividers, subtle card borders |
| Text Primary (Slate) | `#0F172A` | Headings and body text |
| Text Secondary (Muted Slate) | `#475569` | Captions, metadata, timestamps |
| Success | `#16A34A` | Approved / Checked-in status |
| Warning | `#D97706` | Pending approval status |
| Error | `#DC2626` | Rejected / validation errors |

*Signature gradient*: `#2563EB` (Royal Blue) → `#7C3AED` (Indigo Purple) for headers, splash accent, and primary CTA highlights.  
*Dark mode counterpart*: Planned using deep slate-indigo surfaces (`#0B1020`, `#131A2E`) with lifted blue (`#60A5FA`) and purple (`#A78BFA`) accents.

### Planned Scaffolding Commands (Once Flutter SDK & Android SDK Are Installed)
```powershell
cd Source-Code
flutter doctor
flutter create . --project-name visora --org com.visora --platforms=android,web
```
After creation, update Android `namespace` and `applicationId` (and package path) from `com.visora.visora` to **`com.visora.app`** while keeping the Dart package name `visora`.

### Files Created / Modified in Prompt 1
- **Created**: `PROMPT_LOG.md`
- **Modified**: None (existing files preserved untouched)

### Errors / Blockers
- `flutter` CLI not installed / not in PATH.
- `dart` CLI not installed / not in PATH.
- Android SDK directory (`C:\Users\HARINI\AppData\Local\Android\Sdk`) does not exist yet despite `ANDROID_HOME` pointing to it.
- No Git commit or push performed (awaiting user approval).

---

## Prompt 2 — Organized Project Folder Structure

- **Date**: 2026-12-22 20:58 IST
- **Status**: Complete

### Objectives
1. Create a clean, scalable Flutter folder architecture inside `Source-Code/lib/`.
2. Create folders for images, icons, and screenshots (without overwriting existing files).
3. Track empty folders in Git using `.gitkeep`.
4. Do not implement any additional features yet.

### Folders Created

**Flutter Application (`Source-Code/lib/`)**:
- `Source-Code/lib/screens/` — UI screens/pages (dashboard, visitor form, records, approvals, reports, settings, etc.)
- `Source-Code/lib/models/` — Data models & serialization (Visitor, User, Message, etc.)
- `Source-Code/lib/services/` — Business logic, API/repository layer, export, notifications
- `Source-Code/lib/database/` — Local offline-first persistence layer (schema, helpers, DAOs)
- `Source-Code/lib/widgets/` — Reusable UI components (cards, badges, inputs, buttons)
- `Source-Code/lib/themes/` — Material 3 blue, purple & white light/dark theme tokens
- `Source-Code/lib/utils/` — Validators, formatters, constants, extensions

**App Bundled Assets (`Source-Code/assets/`)**:
- `Source-Code/assets/images/` — Bundled app images & illustrations
- `Source-Code/assets/icons/` — Bundled app icons & custom SVG/PNG glyphs
- `Source-Code/assets/screenshots/` — App-local screenshot folder

**Documentation / Repo-Level Assets (`assets/`)**:
- `assets/images/` — Documentation/store graphics (new)
- `assets/icons/` — Documentation/store icons (new)
- `assets/screenshots/` — Already existed (preserved untouched)

### Notes
- Each new empty folder includes a `.gitkeep` file so Git tracks the structure (consistent with repository `.gitignore` rule `!**/.gitkeep`).
- Existing files (including `Source-Code/README.md`, `assets/README.md`, and `assets/screenshots/.gitkeep`) were not modified or overwritten.
- No feature code was implemented.
- No keyloggers or monitoring software were inspected or executed.
- No Git commit or push performed (awaiting user approval).

---

## Prompt 3 — Professional Visora Logo & Preview Screen

- **Date**: 2026-12-22 20:59 IST
- **Status**: Partial (Logo designed, saved as PNG, registered in `pubspec.yaml`, and preview screen implemented; runtime verification blocked because Flutter/Dart SDK is still not installed)

### Objectives
1. Design a clean, premium, minimal Visora logo combining a visitor, entry gate, and checkmark in blue, purple, and white.
2. Save the logo inside `assets/icons/`.
3. Register the logo asset in `Source-Code/pubspec.yaml`.
4. Build a Material 3 preview screen displaying the logo and "Visora" name.
5. Attempt to verify the app runs without errors (report actual result/blocker).

### Logo Design Details
- Generated using the `image-generator` subagent (1024×1024) and converted losslessly to PNG via `.NET System.Drawing`.
- Visual elements: rounded-square badge with royal blue (`#2563EB`) to indigo purple (`#7C3AED`) diagonal gradient on a crisp white background, containing a white arched **entry gate**, a centered **visitor silhouette**, and a **checkmark** integrated at the bottom-right corner of the gate.
- Saved to:
  - `Source-Code/assets/icons/visora_logo.png` (bundled Flutter asset)
  - `assets/icons/visora_logo.png` (documentation/root asset copy)

### Files Created
- `Source-Code/assets/icons/visora_logo.png`
- `assets/icons/visora_logo.png`
- `Source-Code/pubspec.yaml` (registers `assets/icons/visora_logo.png`)
- `Source-Code/lib/screens/logo_preview_screen.dart` (Material 3 preview screen showing logo, gradient "Visora" title, "Visitor Log Management" subtitle, and badge)
- `Source-Code/lib/main.dart` (minimal Material 3 app launching `LogoPreviewScreen`)

### Verification & Errors (Actual)
- `flutter --version`: **FAILED** (`flutter` is not recognized / not installed).
- `dart --version`: **FAILED** (`dart` is not recognized / not installed).
- Because the Flutter SDK is not installed on this machine, `flutter pub get`, `flutter analyze`, and `flutter run` could not be executed yet.
- Code was manually verified for Dart 3 / Material 3 compatibility, exact asset path match (`assets/icons/visora_logo.png`), and `const`/null-safety correctness.

### Rules Compliance
- Existing files overwritten: None.
- Other features implemented: None.
- Keylogger / monitoring software: None inspected or executed.
- Git commit / push: Not performed (awaiting user approval).

---

## Prompt 4 — Professional Material 3 Application Theme

- **Date**: 2026-12-22 21:41 IST
- **Status**: Complete (Static analyzer check blocked because Flutter/Dart SDK is still not installed)

### Objectives
1. Build reusable Material 3 light and dark themes inside `Source-Code/lib/themes/`.
2. Use Royal Blue (`#2563EB`), Purple (`#7C3AED`), and White (`#FFFFFF`) as core palette tokens.
3. Add modern, readable typography, rounded cards/buttons/inputs, and subtle blue/purple gradients.
4. Apply the theme consistently across `main.dart` and `LogoPreviewScreen`.
5. Preserve the existing Visora logo and project structure; add no extra features.

### Files Created
- `Source-Code/lib/themes/app_colors.dart` — Core light/dark palette, semantic status colours, and blue/purple gradients
- `Source-Code/lib/themes/app_typography.dart` — Light/dark Material 3 `TextTheme` hierarchy (offline-safe, no external font package needed)
- `Source-Code/lib/themes/app_theme.dart` — `AppTheme.lightTheme`, `AppTheme.darkTheme`, `VisoraGradients` `ThemeExtension`, rounded card/button/input/dialog/chip/navigation bar/snackbar styles
- `Source-Code/lib/themes/themes.dart` — Barrel export for theme modules

### Files Updated
- `Source-Code/lib/main.dart` — Wired `AppTheme.lightTheme`, `AppTheme.darkTheme`, and `ThemeMode.system`
- `Source-Code/lib/screens/logo_preview_screen.dart` — Switched hardcoded styles to `Theme.of(context)` (`colorScheme`, `textTheme`, `cardTheme`) and `VisoraGradients`

### Static Checks & Errors (Actual)
- `flutter --version`: **FAILED** (`flutter` not recognized / not installed).
- `dart --version`: **FAILED** (`dart` not recognized / not installed).
- `flutter analyze` could not be executed until Flutter SDK is installed.
- Manual audit performed on all Dart files in `Source-Code/lib/`:
  - Uses `CardThemeData` and `DialogThemeData` (current Flutter 3.27+ Material 3 API).
  - Uses `WidgetStateProperty` (replacing deprecated `MaterialStateProperty`).
  - Uses `Color.fromRGBO` (avoiding deprecated `withOpacity`).
  - Zero missing imports, matching types, proper `const` usage, and null-safety compliance.
  - Note: If an older Flutter SDK (< 3.27) is installed later, `CardThemeData`/`DialogThemeData` will need to match that SDK version.

### Rules Compliance
- Visora logo preserved untouched.
- Project folder structure preserved.
- No additional features implemented.
- Keylogger / monitoring software: None inspected or executed.
- Git commit / push: Not performed (awaiting user approval).



