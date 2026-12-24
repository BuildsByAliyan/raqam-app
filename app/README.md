# RAQAM demo app

Flutter app, farzi data ke sath. Koi backend ya API key nahi.

```bash
flutter create --platforms=android --project-name raqam --org com.buildsbyaliyan .
flutter pub get
flutter test
flutter run
```

GitHub par push karne se `.github/workflows/app.yml` test chala kar APK banata hai aur Releases mein daalta hai.

Demo login: `demo@raqam.test` / `raqam123`

Signing ke liye repo secrets: `KEYSTORE_BASE64`, `KEYSTORE_PASSWORD`.
