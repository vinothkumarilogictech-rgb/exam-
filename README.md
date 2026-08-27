# Office Management

This project is arranged to follow the WorkLog project's backend + Flutter application layout.

```text
Office-Management/
├── backend/
│   ├── api/
│   ├── apps/
│   │   ├── branches/
│   │   ├── exams/
│   │   └── expenses/
│   ├── templates/
│   ├── static/
│   ├── app.py
│   └── flask_erp.db
│
└── flutter_app/
    ├── lib/
    │   ├── config/
    │   ├── providers/
    │   ├── services/
    │   ├── screens/
    │   ├── widgets/
    │   ├── main.dart
    │   ├── models.dart
    │   └── app_theme.dart
    ├── android/
    ├── ios/
    ├── web/
    ├── windows/
    ├── macos/
    └── linux/
```

Only the four requested modules are enabled: Dashboard, Branch Management, Exam Management and Expense.
