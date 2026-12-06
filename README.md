# GTArus — Street Sandbox
## 0.4.0-alpha.4
Offline Android sandbox, libGDX / OpenGL ES, Java 17, ARM64/x86_64.
- 2 x 2 km streamed procedural city, parks, warehouse, gas station and skate park.
- Stand-up scooter and sedan GLB models, textured humanoid with skeletal locomotion.
- Separate camera drag, floating joystick, throttle, brake, manual, hop, tailwhip and 180 trick controls.
- First-person default; CAM toggles third person. RIDE mounts/exits a nearby vehicle. Choose HOP/WHIP/180 and press JUMP. MANUAL raises the front end while rolling.
- Fictional smoke toggle, particle effect and prop. No dedicated smoking motion-capture clip.
- Collision impulse, airborne tumble and recovery for NPCs; not a full articulated rigid-body ragdoll.
- Existing missions, progress, day/night and minimap.
## Build
Run `python3 ci/fetch_assets.py` before Gradle; requires internet during asset preparation only. Runtime does not fetch models or require internet. CI validates GLB header/length, builds and runs an Android 15 emulator test of loaded assets, FPS/TPS switch, mount, jump, landing and smoke toggle before releasing.
## Assets
The source models are CC0 according to their respective Innerscene pages:
- https://www.innerscene.com/tools/library/3d-parts/electric-stand-up-scooter-f45e8d31
- https://www.innerscene.com/tools/library/3d-parts/sedan-car-42109739
- https://www.innerscene.com/tools/library/3d-parts/locomotion-collection-sam-3d-person-animated-dc23800f (MakeHuman-derived CC0)
Optional Poly Haven CC0 textures: asphalt_01, concrete_floor_02, brick_wall_001.
## Limitations
Buildings are still procedural; player mounting posture and NPC collision motion are approximate. Not a GTA V-level renderer or full ragdoll simulation. Actual device performance, model orientation and visual quality require physical-device verification. See Actions for actual build status.

## Alpha 8
Real-city geometry is based on OSM, not the original GTA map. Added CC0 facade and ground materials, balconies, curbs, lamps, lower first-person riding camera, separate articulated Verlet ragdoll with segment constraints, and a fictional bottle prop. The ragdoll is a lightweight custom solver, not a full Bullet rigid-body implementation. Asset provenance is recorded in APK assets/street/surface-credits.txt and city-credits.txt.

## Alpha 9
Separate pedestrian paths, smoothed turns, collision avoidance, animated female character (Maya, Innerscene CC0), older appearance variants, melee animation, optional full HUD, revised first-person item posing and stunt camera. The abstract arcade visual effect does not model any real substance. City is still OSM-based with authored facades, not a GTA V asset import. Older character variants use the female model with gray hair and altered posture rather than a dedicated elderly sculpt.
