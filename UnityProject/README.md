# GTArus Unity migration

This directory is the parallel Unity 6 LTS + URP implementation. The existing Android/libGDX app remains intact until each replacement subsystem is implemented and validated.

## Current migration slice

- Unity editor baseline: 6000.3.0f1.
- URP 17.3.0, Input System 1.14.2, Newtonsoft JSON 3.2.2, glTFast 6.14.1.
- `GTArus.Map`: parses the original `city.json` schema (road tuple arrays; building/green/water polygon objects), retains local metre coordinates, indexes roads/buildings/areas, queries water/green zones, tests building collision and selects a spawn road.
- `StreetMapWorld`: loads the staged OSM JSON from StreamingAssets, extrudes mapped building footprints, triangulates concave roofs/parks/water, builds separate road/footway meshes, adds static ground, road, footway and building MeshColliders, and streams 48 m mesh chunks around a supplied player transform. Collinear OSM ring vertices are filtered before triangulation.
- Map import rejects building footprints intersecting road corridors or previously accepted buildings, generates obstacle-aware sidewalks, and exposes road-graph, bridge, water-radius and walkability queries.
- `GTArus.Game`: a playable-scene bootstrap loads the original Arzamas map, creates the original human GLB player, starts the camera and spawns the scooter plus optional original bicycle/pitbike. The editor scene builder refuses to proceed if the required human, scooter, sedan or human animation clips did not import.
- `GTArus.Assets`: explicit catalog for the original GLB character, vehicle and prop IDs, imported animation subassets, direct clip playback through Animator Playables/legacy Animation, first-person mesh visibility, and original-style articulated rider IK for scooter, bicycle and pitbike.
- `GTArus.Save`: first-run Android bridge reads the existing `street-sandbox-v2` SharedPreferences file and carries over player progress, Valera progression, settings, debt and all `StreetLife` inventory counters. The legacy file is retained.
- Editor setup tools configure the original Android application ID, IL2CPP ARM64, Vulkan + GLES3, min API 26, target API 35, and generate a URP mobile profile (95 m shadows, two cascades, 2048 main shadow map, 2x MSAA, HDR disabled).
- `ci/stage_unity_content.py` stages the exact output of the existing asset and Arzamas OSM download pipeline into Unity; required models/map are validated. Download scripts now retry transient host errors, cache validated assets and make GLB preprocessing idempotent.
- GitHub Actions runs EditMode tests followed by a Unity 6 Android ARM64 APK build and artifact upload. The build method generates a real playable scene and refuses to build if the required original assets/animations are absent.
- Editor tests cover map parsing, collision queries, water/green membership, spawn selection, malformed input, concave/collinear polygon triangulation, save round-tripping, original player movement tuning, vehicle profiles and named-skeleton ragdoll recovery.

## Original content pipeline

The existing Android build downloads the original GLB files and the Arzamas OSM export during CI. The Unity pipeline must consume those same generated files; it must not regenerate an unrelated map or silently substitute missing models. The source pipeline currently lives in `ci/fetch_assets.py`, `ci/prepare_first_person.py`, `ci/split_skin_palettes.py`, `ci/fetch_city.py` and `ci/fetch_city_models.py`.

## Not yet migrated / not yet validated

This is the first playable-session slice, not feature parity with the original game. Missions and their interactions, full StreetLife inventory/economy UI, interiors, police, audio, day/night, post-processing, detailed vehicle damage, ambient NPC panic/interaction behaviours, detailed vehicle damage, missions, and save calls for every legacy gameplay system remain to be migrated. Model orientation, skeleton bone-name compatibility, map rendering and actual mobile frame time still require runtime verification.

The original Arzamas and GLB asset staging step has now succeeded in GitHub Actions. The Unity test job then stopped before launching the Editor because the repository has no Unity license secrets configured. Retry/cache handling and a fast license guard are now in place. Unity Editor compilation, EditMode results, emulator startup and APK have not yet been verified. Do not treat this branch as a completed migration.


## Free Unity Personal CI activation

Unity Personal is free for eligible game developers and supports Android publishing. The current Personal threshold is USD 200,000 over the prior 12 months; eligibility depends on the Unity definition of your finances.

A local Unity **Editor is not required** to activate the CI license. GameCI v4's supported Personal workflow is:

1. On a Windows, macOS, or Linux computer, install **Unity Hub only** (you do not need to install Unity Editor).
2. Sign in with your Unity account.
3. In Unity Hub, open **Preferences/Settings → Licenses → Add → Get a free Personal license** and complete activation.
4. Confirm the file exists:
   - Windows: `C:\\ProgramData\\Unity\\Unity_lic.ulf`
   - macOS: `/Library/Application Support/Unity/Unity_lic.ulf`
   - Linux: `~/.local/share/unity3d/Unity/Unity_lic.ulf`
5. Add the full contents of that `.ulf` file to repository Actions secret `UNITY_LICENSE`; add `UNITY_EMAIL` and `UNITY_PASSWORD` as secrets. Never commit the license file or send it in chat.
6. Sign out of Unity Hub after copying the file (Unity Hub returns a Personal seat on sign-out), then run **Unity migration tests** on branch `migration/unity6-urp`.

The old GameCI ALF/manual-activation workflow is deliberately not used: current GameCI v4 docs require a locally activated ULF for Personal, and the older ALF action/portal flow is deprecated or unsupported. This repository does not attempt to bypass Unity licensing.

The project must never publish an APK artifact unless Unity Editor completed the Android build and the APK verification step succeeded.
