<div align="center">

<img src="https://github.com/user-attachments/assets/68c41b0f-2298-420b-b847-31165faaa502" alt="QazSmartVision.AI" width="480">

# Palm SDK — Flutter samples

**Palm detection and palm recognition for Flutter, on Android and iOS.**<br>
Everything runs on the device, with no network connection.

![Android 7.0+](https://img.shields.io/badge/Android-7.0%2B-3DDC84?logo=android&logoColor=white)
![iOS 16+](https://img.shields.io/badge/iOS-16%2B-000000?logo=apple&logoColor=white)
![Flutter 3.50+](https://img.shields.io/badge/Flutter-3.50%2B-02569B?logo=flutter&logoColor=white)
![On-device](https://img.shields.io/badge/runs-100%25%20on--device-success)

[Screenshots and video](#sample-app-screenshots-and-video) · [Sample app](#sample-app) · [Flutter plugin](#flutter-plugin) · [Requirements](#requirements) · [Build and run](#build-and-run) · [Licenses](#licenses)

</div>

## Sample app screenshots and video

<p align="center">
  <a href="https://pub-61ba5c5d7d794c4bbe52260a9e3aec89.r2.dev/palm-sdk/phone-demo.mp4"><img src="https://github.com/user-attachments/assets/fe3457bd-76e6-4989-a06f-10ed3e4cf421" width="280" alt="Palm Demo enrolling a palm and identifying it with the live camera"></a><br>
  <em>Recorded on an iPhone with the iOS sample app. <a href="https://pub-61ba5c5d7d794c4bbe52260a9e3aec89.r2.dev/palm-sdk/phone-demo.mp4">Watch the full video</a>.</em>
</p>

<p align="center">
  <a href="https://github.com/user-attachments/assets/79f4c765-9e09-49e2-beef-a8818319edcb"><img src="https://github.com/user-attachments/assets/79f4c765-9e09-49e2-beef-a8818319edcb" width="24%" alt="Palm Demo home screen with enroll, identify, enrolled palms and Quickstart options"></a>
  <a href="https://github.com/user-attachments/assets/74a17a93-7dfc-4c7c-bde0-12e4554f7174"><img src="https://github.com/user-attachments/assets/74a17a93-7dfc-4c7c-bde0-12e4554f7174" width="24%" alt="Enrolling a palm from the live camera, with the palm outlined in the frame"></a>
  <a href="https://github.com/user-attachments/assets/37bf2b6a-9cd1-47a5-9a75-0536285664dc"><img src="https://github.com/user-attachments/assets/37bf2b6a-9cd1-47a5-9a75-0536285664dc" width="24%" alt="Live camera identifying an enrolled palm with a match score of 0.86"></a>
  <a href="https://github.com/user-attachments/assets/7c96e9cc-be2a-4f9b-b5bc-7a8fc932465b"><img src="https://github.com/user-attachments/assets/7c96e9cc-be2a-4f9b-b5bc-7a8fc932465b" width="24%" alt="Photo identified as an enrolled person with a match score of 0.92"></a><br>
  <em>Home, live enrollment, live identification, and identification from a photo.</em>
</p>

## Sample app

This repository contains the Palm SDK plugin (`qsvpalm/`) and the sample app (`palm_demo/`).

```text
PalmDemo-Flutter/
├── palm_demo/                        Palm Demo sample, with the in-app Quickstart (Dart)
└── qsvpalm/                          Palm SDK plugin, with the Android AAR and iOS XCFramework
```

- **Palm Demo:** enroll palms from the photo library or the live camera, identify from a photo or
  the live camera, and browse or delete enrolled palms.

The live camera has two modes. **Stop on match** (the default) stops as soon as an enrolled person
is recognized. **Real-time** keeps identifying. When enrolling, the app asks for the whole palm in
the center of the frame and rejects cut-off or blurred scans.

## Flutter plugin

`qsvpalm` is the same Palm SDK as the native Android and iOS libraries, packaged for Flutter. It uses the same models, the same license and the same templates. Only the calls are different: Dart instead of Kotlin or Swift. For the SDK itself, see the [SDK README](https://github.com/QazSmartVision-AI/PalmSDK-Android-iOS#readme).

### Add the package

Copy `qsvpalm/` into your project and add it to `pubspec.yaml`:

```yaml
dependencies:
  qsvpalm:
    path: qsvpalm
```

Then run `flutter pub get`. The Android library and the iOS framework are included in the plugin.

### Platform setup

- **Android:** minimum SDK 24 (Android 7.0). Tell the build not to strip the SDK's native library, in `android/app/build.gradle.kts`:

  ```kotlin
  android {
      packaging { jniLibs { keepDebugSymbols += "**/libqsvpalm.so" } }
  }
  ```
- **iOS:** minimum deployment target 16.0 (in Xcode, **Runner** → **Minimum Deployments**). Add the usage descriptions to `Info.plist`, for the live camera and for picking photos:

  ```xml
  <key>NSCameraUsageDescription</key>
  <string>The camera reads palms in live view.</string>
  <key>NSPhotoLibraryUsageDescription</key>
  <string>Pick palm photos to enroll or identify.</string>
  ```

### Use it

Create one `QsvPalm` and reuse it. Creating it checks the license and loads the models.

```dart
final sdk = await QsvPalm.create(license);            // throws PalmException

final image = await PalmImage.fromFile(path);
final palm = await sdk.detect(image);
if (palm != null && palm.isUsable) {
  final sharpness = await sdk.sharpness(image);       // the sample requires 0.4 to enroll
  final template = await sdk.extractTemplate(image);
  final score = await QsvPalm.verify(template, enrolledTemplate);
  final samePalm = score > 0.71;
}
await image.dispose();
```

To compare one template with many, use `QsvPalm.scores(template, enrolledTemplates)`. A template is 512 bytes; save the bytes as they are.

### Live camera

The plugin takes camera frames from any camera package; the sample uses [`camera`](https://pub.dev/packages/camera). Turn each frame into an upright, unmirrored `PalmImage`, and skip frames while one is being read:

```dart
var busy = false;
await controller.startImageStream((frame) async {
  if (busy) return;
  busy = true;
  final image = await PalmImage.fromCameraFrame(
    width: frame.width,
    height: frame.height,
    planes: [for (final p in frame.planes) PalmPlane(p.bytes, p.bytesPerRow, p.bytesPerPixel)],
    rotation: Platform.isIOS ? 0 : camera.sensorOrientation,
    mirror: Platform.isIOS && camera.lensDirection == CameraLensDirection.front,
  );
  try {
    final palm = await sdk.detect(image);
    if (palm != null && palm.isUsable) {
      final template = await sdk.extractTemplate(image);
      // compare the template
    }
  } finally {
    await image.dispose();
    busy = false;
  }
});
```

Ask for `ImageFormatGroup.yuv420` on Android and `bgra8888` on iOS, and lock the capture to portrait. The sample app's [camera frames](palm_demo/lib/camera_frames.dart) does this.

### Errors

If the license check fails, `QsvPalm.create` throws a `PalmException`, and its `code` tells you why:

| `PalmException.code` | Cause |
| --- | --- |
| `licenseInvalid` | The license is missing or malformed, is for another platform, or doesn't include Palm. |
| `licenseAppMismatch` | The license doesn't cover this app's application ID or bundle identifier. |
| `licenseExpired` | The license has expired. |

## Requirements

- Flutter 3.50 or later
- For iOS, a Mac with Xcode
- A device with Android 7.0 (API 24) or later, or iOS 16 or later

The SDK runs on Android (arm64-v8a, armeabi-v7a, x86, x86_64), iOS devices (arm64) and the iOS Simulator (arm64 and x86_64).
The x86 and x86_64 libraries have not been tested yet. The live camera needs a real device.

## Build and run

1. Clone the repository.
2. Connect a device and run:

   ```sh
   cd palm_demo
   flutter pub get
   flutter run
   ```

For an iPhone, first open `palm_demo/ios/Runner.xcworkspace` and choose your development team under
**Signing & Capabilities**.

The included licenses cover the application ID and bundle identifier
`ai.qazsmartvision.palmdemo`. For your own, [request a license](#licenses). A bundle identifier can
belong to only one Apple team, so if Xcode cannot register it for yours, use your own.

## Licenses

The SDK needs a license to run. Pass it as a string that starts with `QSVL1.`. A license is for one
platform and covers the application IDs or bundle identifiers it names, so Android and iOS each need
their own. The sample app includes development licenses (`palm_demo/lib/config.dart`), valid through
December 31, 2027, which do not unlock your own app.

### Get a license

**Free 30-day trial (self-service).** Sign up at the [License Portal](https://lic.qazsmartvision.com/)
with your company name and work email. The sign-in code arrives by email. Then:

1. Choose **Palm SDK** and **Android** or **iOS**.
2. Enter your application ID or bundle identifier, for example `com.yourcompany.yourapp`. You can
   enter several, one per line or separated by commas, or a prefix ending in `.*` to cover every
   identifier under it.
3. Click **Generate trial license**. The key appears in a dialog. Copy it, and it stays under
   **License history**. Download the `.txt` file if you prefer.

iOS bundle identifiers use letters, digits, hyphens and dots, and must not contain underscores.

**Perpetual license (paid).** For a license with no expiry date, or for longer terms, email
[info@qazsmartvision.com](mailto:info@qazsmartvision.com) with your company, the platforms you need,
and your application IDs. Our team issues the license after payment.

The SDK includes ncnn (BSD-3-Clause), and OpenMP on iOS.

## Support

Questions about the SDK, licenses or the sample: [info@qazsmartvision.com](mailto:info@qazsmartvision.com).
