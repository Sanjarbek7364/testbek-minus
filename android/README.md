# Testbek Android
Package: uz.testbek.app. Native Android WebView shell containing the existing Testbek app, with local assets served under an isolated HTTPS origin, native file picker/export, and automatic update checks (default on). New APK installs require Android confirmation.

Build: GitHub Actions builds an aligned unsigned APK. Release signing must use the same privately held Android signing key for every version. Never commit signing keys or passwords. After signing, publish a release tagged android-vX.Y.Z with Testbek.apk and update android/update.json with packageName, versionCode, versionName, downloadUrl and SHA-256. Install checks also compare the package name, version, and signing certificate. The Windows release workflow is separate.
