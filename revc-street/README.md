# reVC Street — Android development branch

This branch builds a native ARM64 Vice City engine from a pinned public reVC Android Evolved source revision. The original GTArus prototype stays on main.

Upstream: https://github.com/codepdbh/reVC-android-evolved-ENHANCED-MOD
Revision: f5676c0adeb5fdb28e26ae1af3e0bda759679690

## Alpha 1 scope
- Faggio **temporary donor vehicle**: horn button triggers a grounded hop; original steering and wheelie physics preserved.
- R3 toggles a short cosmetic smoke particle effect on foot or on a bike. No cigarette prop or new animation yet.
- Existing draw-distance option starts at 1.65.
- Separate Android package com.revc.game.street; data directory /sdcard/reVC-Street.
- ARM64 only; upstream Enhanced renderer and texture streaming retained.

## Build and installation
GitHub Actions > reVC Street Android > artifact. APK contains engine only, no game assets. Provide your own legitimate Vice City game files and compatible Enhanced mod assets as described by upstream. Never copy models/txd.img, models/txd.dir or data/caps.dat from another device/mod. Do not copy incompatible saves. Grant file access when prompted.

This is an experimental engine patch. CI compilation is not gameplay verification: no game assets are available on the runner. Do not describe the Faggio as a completed rental scooter. Original scooter mesh, collision geometry, standing rider animation, city-wide parking placement and custom shaders are pending. Upstream licensing/distribution rights require review before distributing upstream binaries publicly; this branch contains only our small patch and build recipe.
