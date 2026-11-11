# Mac development setup

Run commands from this project's root. Flutter analysis and tests can pass even
when native platform tooling is incomplete. `flutter doctor -v` checks that tooling;
its Android/iOS warnings are separate from Dart analyzer or test failures.

## Android

Keep the existing Android SDK and its installed platforms. Set `ANDROID_HOME` to
that SDK if needed. Install Android SDK Command-line Tools through Android Studio's
SDK Manager, or download Google's official Mac command-line tools and place their
contents under `$ANDROID_HOME/cmdline-tools/latest/`. The executable must be at
`$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager`, without another nested
`cmdline-tools` directory. Do not replace the SDK with a second empty installation.

Review and accept the SDK licenses interactively:

```sh
flutter doctor --android-licenses
flutter doctor -v
```

The project requires the compile SDK declared in `android/app/build.gradle.kts`
(currently API 37) and Java 17. Existing installed SDK components do not establish
that every available SDK license has been accepted.

## iOS

Install the complete Xcode application from the Mac App Store. Apple's Command
Line Tools alone cannot build this app for iOS. With Xcode at its default location:

```sh
sudo xcode-select --switch /Applications/Xcode.app/Contents/Developer
sudo xcodebuild -runFirstLaunch
sudo xcodebuild -license
xcodebuild -downloadPlatform iOS
```

Read and accept Apple's licenses personally. For this project's native plugins,
install CocoaPods if missing:

```sh
brew install cocoapods
pod --version
flutter doctor -v
```

Signing and Runner/ShareExtension app-group provisioning still require separate
configuration and device verification. Tool installation does not verify an iOS
build or store acceptance.

## Dependency and test messages

`Got dependencies!` followed by notices about newer incompatible package versions
means dependency resolution succeeded. Keep `pubspec.lock`; update packages as a
separate, validated change rather than removing constraints to silence notices.

The four tests in `test/voice_pack_assets_test.dart` intentionally skip unless
`VOICE_PACK_EVAL_DIR` points to already downloaded voice archives. To run them:

```sh
flutter test test/voice_pack_assets_test.dart --dart-define=VOICE_PACK_EVAL_DIR=/absolute/path/to/archives
```

The normal suite does not download these assets. See [validation](testing.md) for
the local-asset checks and native-device limits. No app behavior, API/data contract,
workspace location or installed application identity changes with this setup.

References: [Android SDK tools](https://developer.android.com/tools/sdkmanager),
[Flutter iOS setup](https://docs.flutter.dev/platform-integration/ios/setup).
