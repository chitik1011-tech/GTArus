#!/usr/bin/env python3
"""Native Vice Lite bike prototype. Uses the user's existing Faggio assets."""
from pathlib import Path
root=Path("revc-upstream")
def replace_once(s,old,new):
    if s.count(old)!=1: raise RuntimeError("Unexpected upstream source: "+old[:100])
    return s.replace(old,new,1)
p=root/"src/vehicles/Bike.cpp"
s=p.read_text()
s=replace_once(s,"\tm_fLeanInput += (updown - m_fLeanInput)*0.2f*CTimer::GetTimeStep();",'''\t// GTArus: the left analogue stick controls physical bike lean even in free-camera mode.
\tif(GetModelIndex() == MI_FAGGIO)
\t{
\t\tfloat axis = -CPad::GetPad(pad)->GetSteeringUpDown()/128.0f;
\t\tupdown = Abs(axis) > 0.12f ? axis : 0.0f;
\t\t// Horn/L3 is a small physical bunny hop, only when both tyres touch the ground.
\t\tif(m_nWheelsOnGround == 2 && CPad::GetPad(pad)->HornJustDown() &&
\t\t   Abs(speed) > 0.025f && Abs(speed) < 0.8f)
\t\t\tApplyMoveForce(GetUp() * (m_fMass * 0.065f));
\t}
\tm_fLeanInput += (updown - m_fLeanInput)*0.2f*CTimer::GetTimeStep();''')
p.write_text(s)
p=root/"src/core/Game.cpp"
s=p.read_text()
s=replace_once(s,'#include "VarConsole.h"','#include "VarConsole.h"\n#include "Bike.h"\n#include "PlayerPed.h"\n#include "ModelIndices.h"\n#include "PathFind.h"')
marker="void CGame::Process(void)"
assert s.count(marker)==1
s=s.replace(marker,'''// GTArus: supply a single test Faggio without changing the original mission script.
static bool gViceLiteBikeSpawned = false;
static uint32 gViceLiteNextAttempt = 0;
static void ViceLiteSpawnBike()
{
    if(gViceLiteBikeSpawned || CCutsceneMgr::IsRunning() || CReplay::IsPlayingBack())
        return;
    uint32 now = CTimer::GetTimeInMilliseconds();
    if(now < gViceLiteNextAttempt || now < 15000)
        return;
    gViceLiteNextAttempt = now + 2500;
    CPlayerPed *ped = FindPlayerPed();
    if(!ped || !ped->IsPedInControl() || ped->bInVehicle)
        return;
    CStreaming::RequestModel(MI_FAGGIO, 0);
    if(CStreaming::ms_aInfoForModel[MI_FAGGIO].m_loadState != STREAMSTATE_LOADED)
        return;
    for(int i=0; i<6; i++){
        CVector pos = ped->GetPosition() + ped->GetForward() * (3.5f + i*1.3f) + ped->GetRight() * 1.4f;
        bool found = false;
        float z = CWorld::FindGroundZFor3DCoord(pos.x, pos.y, pos.z+2.0f, &found);
        if(!found || Abs(z-pos.z)>2.0f) continue;
        pos.z = z+0.65f;
        int16 count = 0;
        CWorld::FindObjectsKindaColliding(pos, 1.0f, false, &count, 1, nil, false, true, true, true, false);
        if(!CWorld::GetIsLineOfSightClear(ped->GetPosition()+CVector(0,0,0.5f), pos+CVector(0,0,0.5f), true, false, false, true, true, false)) continue;
        if(count) continue;
        CBike *bike = new CBike(MI_FAGGIO, RANDOM_VEHICLE);
        if(!bike) return;
        pos.z = z + bike->GetDistanceFromCentreOfMassToBaseOfModel() + 0.08f;
        bike->SetPosition(pos);
        bike->SetHeading(Atan2(-ped->GetForward().x, ped->GetForward().y));
        bike->bIsStanding = true;
        bike->SetStatus(STATUS_ABANDONED);
        bike->m_nDoorLock = CARLOCK_UNLOCKED;
        bike->bEngineOn = false;
        bike->m_nZoneLevel = CTheZones::GetLevelFromPosition(&pos);
        CWorld::Add(bike);
        gViceLiteBikeSpawned = true;
        return;
    }
}

'''+marker,1)
s=replace_once(s,"\t\tCWorld::Process();","\t\tCWorld::Process();\n\t\tViceLiteSpawnBike();")
# State is reset on a fresh game initialization, not every frame.
# Put definitions early enough for Initialise to see them.
s=s.replace("static bool gViceLiteBikeSpawned = false;\nstatic uint32 gViceLiteNextAttempt = 0;\n","",1)
s=replace_once(s,"int gameTxdSlot;","int gameTxdSlot;\nstatic bool gViceLiteBikeSpawned = false;\nstatic uint32 gViceLiteNextAttempt = 0;")
s=replace_once(s,"bool CGame::Initialise(const char* datFile)\n{","bool CGame::Initialise(const char* datFile)\n{\n\tgViceLiteBikeSpawned = false;\n\tgViceLiteNextAttempt = 0;")
p.write_text(s)
print("Native Faggio spawn, analogue lean and hop patch applied")
