# Vision System Architecture

Vision gives the assistant controlled access to visual context through screenshots, region capture, camera input, and OCR.

## Current Status

The service layer exists for region capture, camera capture, OCR, and vision orchestration. Runtime capability still depends on platform support, user permissions, and native dependencies such as camera devices and OCR libraries.

## Current Components

| Component | Status | File |
| --- | --- | --- |
| Vision orchestration | Implemented | `lib/services/vision/vision_service.dart` |
| Region capture | Implemented | `lib/services/vision/region_capture_service.dart` |
| Camera capture | Implemented | `lib/services/vision/camera_capture_service.dart` |
| OCR engine | Implemented | `lib/services/vision/ocr_engine_service.dart` |
| Screenshot support | Region capture service exists | `lib/services/vision/region_capture_service.dart` calls the native `captureRegion` method on Linux and Windows. No feature in the app calls it to capture today, and it has no consent check or audit yet. GUI control does not use it. App-owned desktop control is planned; see [Desktop Control Design](DESKTOP_CONTROL_DESIGN.md). |
| Screenshot analysis | Not an app GUI path | The app does not post screenshots for GUI automation today. |
| Continuous screen monitor | Planned | Not present |
| Dedicated privacy indicator widgets | Planned | Not present |

## Service Responsibilities

### `VisionService`

Coordinates higher-level vision workflows and composes capture/OCR services.

### `RegionCaptureService`

Captures selected screen regions where native platform support is available.

### `CameraCaptureService`

Initializes camera access, manages capture state, and supports frame/image capture where camera permissions and platform APIs allow it.

### `OcrEngineService`

Extracts text from image data through the configured OCR path. OCR behavior depends on platform and installed native support.

## Data Flow

Typical screenshot analysis flow:

1. User requests a capture or automation action.
2. The region capture service captures a selected region (planned: full screenshot and app-owned desktop control, with consent and audit).
3. Vision/OCR services process image data locally where possible.
4. Optional LLM vision analysis is routed through the configured local provider path.
5. Results are shown to the user before any follow-up desktop action.

Typical camera flow:

1. User grants camera access.
2. `CameraCaptureService` initializes the selected camera.
3. A frame is captured for analysis.
4. OCR or image analysis runs on the captured frame.
5. Camera resources are disposed when no longer needed.

## Platform Support

| Feature | Linux | Windows | Web |
| --- | --- | --- | --- |
| Full screenshot | Desktop-supported | Desktop-supported | Not supported |
| Region capture | Desktop-supported | Desktop-supported | Not supported |
| Camera input | Supported with camera permissions | Supported with camera permissions | Browser-mediated |
| OCR | Depends on native OCR availability | Depends on native OCR availability | Limited |
| Continuous monitoring | Planned | Planned | Not supported |

## Privacy And Safety

- Camera access must be explicit and visible to the user.
- Continuous monitoring must remain opt-in when implemented.
- Screenshots and camera frames should stay local unless the user routes them to a configured provider.
- Temporary image artifacts should be cleaned up when workflows finish.
- Sensitive-content handling should be implemented before adding background monitoring.

## Planned Work

- Continuous screen monitoring service with explicit user consent.
- Dedicated privacy indicators for capture, camera, and monitoring state.
- Consistent retention controls for temporary captures.
- Richer OCR confidence and bounding-box UI.

## Related Documentation

- [System Architecture](SYSTEM_ARCHITECTURE.md)
- [Desktop Control](DESKTOP_CONTROL.md)
- Product Specification: SPEC.md was deleted (see decision D-005).
