# GTArus — Street Sandbox
Native Android 3D sandbox prototype. Original procedural assets. libGDX 1.13.1 (OpenGL ES), Java 17.
## Play
Left joystick moves or drives; drag right side to look. RIDE enters or exits nearby cars/scooters. TRICK jumps or performs a scooter stunt. SMOKE toggles a fictional cigarette animation; FX activates an absurd fictional color/wobble effect. CAM switches view. Explore the suburbs, downtown, shops, gas station, and skate park. Offline, no permissions required.
## Build
GitHub Actions > Android APK > latest successful run > street-sandbox-apk. Alternatively Gradle 8.9, JDK 17, Android SDK 35: gradle :app:assembleDebug.
Prototype: procedural geometry, arcade collision/vehicles, no realistic substance simulation, no missions or multiplayer. Performance/device testing pending.
