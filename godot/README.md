# GTArus Godot prototype

Standalone Godot 4.4.1 project. Existing Java/libGDX app and its workflow are independent.
Open project.godot in Godot 4.4.1, then press F6/F5 (F5 runs the main scene).
Use arrow keys or on-screen arrow buttons to walk around the procedural district.
The prototype includes collision, gravity, follow camera, low-poly buildings and roads.
No network downloads or third-party game assets are required at runtime.
Rendering uses Compatibility (OpenGL ES 3) for Android.

CI: Godot Android APK workflow imports resources, runs a headless startup smoke test,
exports a signed debug APK for arm64-v8a and x86_64, verifies it and uploads
GTArus-Godot-APK under the workflow run's Artifacts section.
Package: com.gtarus.godot, separate from the existing Java app.
Debug key is generated on each CI runner; uninstall the previous prototype if
Android refuses an update because of a different signing key. Not a Play Store release.

For local Android export install matching Godot templates, OpenJDK 17 and
Android SDK build-tools/platform 34; configure SDK paths under Editor Settings.
