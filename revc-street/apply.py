#!/usr/bin/env python3
"""Apply a small, fail-closed Street prototype to the pinned reVC source."""
import pathlib, sys
root=pathlib.Path(sys.argv[1])
def change(path, old, new):
    p=root/path
    s=p.read_text()
    if s.count(old)!=1:
        raise SystemExit(f"{path}: expected exactly one matching anchor, got {s.count(old)}")
    p.write_text(s.replace(old,new,1))

# Existing Faggio as a temporary test vehicle; do not touch global bike handling.
change("src/vehicles/Bike.cpp", "\t\t\tProcessControlInputs(0);",
"""\t\t\tProcessControlInputs(0);
            // Street prototype: a grounded bunny hop, using the existing horn input.
            if (GetModelIndex() == MI_FAGGIO && CPad::GetPad(0)->HornJustDown() &&
                m_nWheelsOnGround > 0 && GetUp().z > 0.6f &&
                Abs(m_vecMoveSpeed.z) < 0.035f) {
                m_vecMoveSpeed.z += 0.115f;
            }""")

change("src/peds/PlayerPed.cpp", '#include "SaveBuf.h"', '#include "SaveBuf.h"\n#include "Particle.h"')
change("src/peds/PlayerPed.cpp", "\tCPad *padUsed = GetPadFromPlayer(this);\n\tm_pWanted->Update();",
"""\tCPad *padUsed = GetPadFromPlayer(this);
    // Cosmetic smoke, independent of the existing driving animation.
    // R3 toggles it; stop automatically on death or leaving the active game state.
    static uint32 streetSmokeUntil = 0;
    static uint32 streetNextPuff = 0;
    const uint32 streetNow = CTimer::GetTimeInMilliseconds();
    const bool streetAllowed = m_nPedState != PED_DEAD && m_nPedState != PED_DIE &&
                               (!bInVehicle || (m_pMyVehicle && m_pMyVehicle->IsBike()));
    if (!streetAllowed) streetSmokeUntil = 0;
    if (streetAllowed && padUsed && padUsed->GetRightShockJustDown()) {
        streetSmokeUntil = streetSmokeUntil > streetNow ? 0 : streetNow + 15000;
        streetNextPuff = streetNow;
    }
    if (streetAllowed && streetSmokeUntil > streetNow && streetNow >= streetNextPuff) {
        CVector smokePos = GetPosition() + GetForward() * 0.16f;
        smokePos.z += 0.65f;
        CParticle::AddParticle(PARTICLE_CIGARETTE_SMOKE, smokePos,
                               CVector(0.0f, 0.0f, 0.018f), nil, 0.08f);
        streetNextPuff = streetNow + 140;
    }
\tm_pWanted->Update();""")

# Existing renderer option, not a new shader system.
change("src/core/Frontend.cpp", "m_PrefsLOD = CRenderer::ms_lodDistScale;", "m_PrefsLOD = 1.65f;")

# Separate package and data folder, ARM64 only.
change("android/launcher/app/build.gradle", 'abiFilters "armeabi-v7a", "arm64-v8a"', 'abiFilters "arm64-v8a"')
change("android/launcher/app/build.gradle", 'applicationIdSuffix ".enhanced"', 'applicationIdSuffix ".street"')
change("android/launcher/app/build.gradle", 'versionNameSuffix "-enhanced"', 'versionNameSuffix "-street-alpha1"')
change("android/launcher/app/build.gradle", r'"\"reVC-EnhancedFixed\""', r'"\"reVC-Street\""')
print("Street patches applied")
