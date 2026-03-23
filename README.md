# 💰 Expense Tracker — Midterm Edition

A Flutter-based personal finance app for tracking daily expenses, managing a buy list, and monitoring a monthly budget. Built with Provider state management and local persistence via SharedPreferences.

---

## 📋 Table of Contents

- [Features](#features)
- [Screenshots](#screenshots)
- [Requirements](#requirements)
- [Setup Instructions](#setup-instructions)
- [Running the App](#running-the-app)
- [Project Structure](#project-structure)
- [Dependencies](#dependencies)
- [API Used](#api-used)

---

## ✨ Features

### 🧾 Expense Tracking
- Add, edit, and delete expenses with a title and amount
- Swipe left to delete an expense with undo support via Snackbar
- View total expenses with an animated counter
- Each expense shows its date, title, and amount

### 🛒 Buy List
- Add items to a buy list with an estimated cost
- Check off items as bought with a visual strikethrough
- Delete individual items
- Move items directly from the buy list to expenses in one tap
- Badge on the bottom nav shows the number of pending items

### 💵 Budget Management
- Set a monthly spending budget in Settings
- Animated progress bar shows how much of the budget has been used
- Color-coded status: green (safe), amber (80%+ used), red (over budget)
- Budget persists across app restarts

### 📡 Live Exchange Rate (REST API)
- Fetches live USD to PHP exchange rate from `open.er-api.com`
- Displays rate and last updated date in Settings
- Shows loading indicator while fetching
- Retry button if the network request fails

### 💾 Local Persistence
- All expenses, buy list items, and budget are saved locally using `shared_preferences`
- Data survives app restarts with no account or login required

### 🎨 UI & UX
- Material 3 design with a green color theme
- Smooth animations: fade transitions, press scale effects, animated budget bar
- Empty state illustrations for both screens
- Bottom navigation with badge counter

---

## ⚙️ Requirements

- Flutter SDK **3.10.0 or higher**
- Dart SDK **3.0.0 or higher**
- Android Studio or VS Code with Flutter extension
- An Android/iOS device or emulator, or a web browser
- **Windows users:** Developer Mode must be enabled (required for symlink support)

---

## 🛠️ Setup Instructions

### 1. Clone the Repository

```bash
git clone https://github.com/EJAndrei/group1_midterm_exam_expenseapp
cd expense_app
```

### 2. Enable Developer Mode (Windows Only)

Flutter requires symlink support on Windows. Open PowerShell and run:

```bash
start ms-settings:developers
```

Then toggle **Developer Mode** to ON and confirm.

### 3. Install Flutter Dependencies

```bash
flutter pub get
```

### 4. Verify Flutter Setup

```bash
flutter doctor
```

Make sure there are no critical errors before proceeding.

---

## ▶️ Running the App

### Run Without Debugger (Recommended)

Press `Ctrl + F5` in VS Code, or run in the terminal:

```bash
flutter run
```

Then select your target device (Chrome, Android emulator, etc.).

### Run on a Specific Device

```bash
# Run on Chrome
flutter run -d chrome

# Run on connected Android device
flutter run -d android

# Run on Windows desktop
flutter run -d windows
```

> ⚠️ **Tip:** Always use `Ctrl + F5` or `flutter run` instead of `F5` to avoid the app pausing in the debugger.

---

## 📁 Project Structure

```
expense_app/
├── lib/
│   └── main.dart          # All app code (models, provider, screens, widgets)
├── test/
│   └── widget_test.dart   # Default Flutter widget tests
├── pubspec.yaml           # Project dependencies
└── README.md              # This file
```

### Key Classes in `main.dart`

| Class | Description |
|---|---|
| `ExpensesProvider` | Central state manager using ChangeNotifier |
| `Expense` | Model for a single expense entry |
| `BuyItem` | Model for a buy list item |
| `ExchangeRate` | Model for the API exchange rate response |
| `MainShell` | Root scaffold with bottom navigation |
| `ExpenseListScreen` | Screen 1 — view and manage expenses |
| `BuyListScreen` | Screen 2 — view and manage buy list |
| `AddEditExpenseScreen` | Form screen for adding or editing an expense |
| `SettingsScreen` | Budget settings and exchange rate display |

---

## 📦 Dependencies

Add these to your `pubspec.yaml` under `dependencies`:

```yaml
dependencies:
  flutter:
    sdk: flutter
  provider: ^6.1.1
  shared_preferences: ^2.2.2
  http: ^1.2.0
```

Install with:

```bash
flutter pub get
```

---

## 🌐 API Used

**Open Exchange Rates API**
- Endpoint: `https://open.er-api.com/v6/latest/USD`
- Method: `GET`
- Auth: None required (free tier)
- Returns: JSON with exchange rates for all currencies against USD
- Used for: Displaying live USD to PHP conversion rate in Settings

Example response:
```json
{
  "result": "success",
  "date": "2024-03-01",
  "rates": {
    "PHP": 56.45,
    "EUR": 0.92
  }
}
```

---

## 👨‍💻 Author

Built as a Midterm project for Mobile Application Development.

---

## 📄 License

This project is for educational purposes only.
