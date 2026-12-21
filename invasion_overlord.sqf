/*
    Invasion Overlord - Master Control Script
    Author: GitHub Copilot
    Date: 2026-01-25
    
    Description: Master script that orchestrates the entire amphibious invasion operation.
    This script controls all phases of the invasion including land, sea, and air components.
*/

if (!isServer) exitWith {
    systemChat "[OVERLORD] Run this script on the server.";
};
if ((missionNamespace getVariable ["INVASION_activeOperationId", ""]) != "") exitWith {
    systemChat "[OVERLORD] An invasion is already active.";
};
if (missionNamespace getVariable ["INVASION_overlordPending", false]) exitWith {
    systemChat "[OVERLORD] Already waiting for a player near an eligible ship and beach.";
};
INVASION_overlordPending = true;

systemChat "=== INVASION OVERLORD INITIALIZING ===";
INVASION_primaryBeach = "";
INVASION_beachTrenchMarker = "";
INVASION_selectedCarrier = objNull;
publicVariable "INVASION_primaryBeach";
publicVariable "INVASION_selectedCarrier";
systemChat "[OVERLORD] Waiting for a player near an eligible ship and beach.";
private _placement = [] execVM "beach_placement.sqf";
waitUntil {sleep 0.1; scriptDone _placement};
INVASION_overlordPending = false;

if (INVASION_primaryBeach == "" || {INVASION_primaryBeach != INVASION_beachTrenchMarker} || {isNull INVASION_selectedCarrier} || {!alive INVASION_selectedCarrier}) exitWith {
    systemChat "[OVERLORD] Beach placement failed; invasion aborted.";
};

INVASION_beachMarkers = [INVASION_primaryBeach];
publicVariable "INVASION_beachMarkers";
systemChat format ["[OVERLORD] Landing zone: %1", INVASION_primaryBeach];

private _bunker = missionNamespace getVariable ["INVASION_beachHQBunker", objNull];
if (isNull _bunker) exitWith {
    systemChat "[OVERLORD] HQ bunker not found; beachhead objective not created.";
};

if (!isClass (configFile >> "CfgVehicles" >> "Flag_CSAT_F")) exitWith {
    systemChat "[OVERLORD] Required CSAT flag class is unavailable.";
};

private _bunkerBounds = boundingBoxReal _bunker;
private _flagPos = _bunker modelToWorld [0, ((_bunkerBounds select 0) select 1) - 4, 0];
private _flag = createVehicle ["Flag_CSAT_F", _flagPos, [], 0, "NONE"];
if (isNull _flag) exitWith {
    systemChat "[OVERLORD] Could not create the beachhead flag.";
};
_flag allowDamage false;

private _beachPos = getMarkerPos INVASION_primaryBeach;
private _sectorId = format ["INVASION_beachSector_%1_%2", floor (diag_tickTime * 1000), floor (random 1000000)];
private _sector = createMarker [_sectorId, _beachPos];
_sector setMarkerShape "ELLIPSE";
_sector setMarkerSize (getMarkerSize INVASION_primaryBeach);
_sector setMarkerDir (markerDir INVASION_primaryBeach);
_sector setMarkerBrush "Border";
_sector setMarkerColor "ColorRed";
_sector setMarkerText "Capture the beachhead";

[west, _sectorId, ["Secure the CSAT flag behind the HQ bunker.", "Capture the beachhead", ""], _flag, "ASSIGNED", 1, true, "attack", true] call BIS_fnc_taskCreate;
INVASION_activeOperationId = _sectorId;

_flag setVariable ["INVASION_beachTask", _sectorId, true];
_flag setVariable ["INVASION_beachSector", _sector, true];
INVASION_beachFlag = _flag;
publicVariable "INVASION_beachFlag";

INVASION_fnc_secureBeach = {
    params ["_flag", "_caller"];
    if (!isServer || {isNull _flag} || {isNull _caller}) exitWith {};
    if !(_flag isEqualTo (missionNamespace getVariable ["INVASION_beachFlag", objNull])) exitWith {};
    if (!isPlayer _caller || {!alive _caller} || {side group _caller != west} || {_caller distance _flag > 5}) exitWith {};
    if (_flag getVariable ["INVASION_secured", false]) exitWith {};

    private _taskId = _flag getVariable ["INVASION_beachTask", ""];
    private _sector = _flag getVariable ["INVASION_beachSector", ""];
    if (_taskId == "" || {_sector == ""}) exitWith {};
    if ((missionNamespace getVariable ["INVASION_activeOperationId", ""]) != _taskId) exitWith {};

    _flag setVariable ["INVASION_secured", true, true];
    INVASION_activeOperationId = "";
    if (!isNil "INVASION_airStrikeHandle") then {
        if !(scriptDone INVASION_airStrikeHandle) then { terminate INVASION_airStrikeHandle; };
    };
    deleteVehicle _flag;
    INVASION_beachFlag = objNull;
    publicVariable "INVASION_beachFlag";
    [_taskId, "SUCCEEDED", true] call BIS_fnc_taskSetState;
    deleteMarker _sector;
    systemChat "[OVERLORD] BLUFOR secured the beachhead.";
};

if (isNil "INVASION_beachCaptureHandler") then {
    INVASION_beachCaptureHandler = "INVASION_beachCaptureRequest" addPublicVariableEventHandler {
        params ["_name", "_request"];
        _request call INVASION_fnc_secureBeach;
    };
};

[_flag, ["SECURE BEACH HEAD", {
    params ["_target", "_caller"];
    if (isServer) then {
        [_target, _caller] call INVASION_fnc_secureBeach;
    } else {
        INVASION_beachCaptureRequest = [_target, _caller];
        publicVariableServer "INVASION_beachCaptureRequest";
    };
}, nil, 1.5, true, true, "", "alive _target && {alive _this} && {side group _this == west} && {!(_target getVariable ['INVASION_secured', false])}", 5]] remoteExec ["addAction", 0, _flag];

// Reset the campaign state whenever Overlord is started.
INVASION_waveHistory = [];
INVASION_spawnedUnits = [];
INVASION_spawnedVehicles = [];

// Phase 1: Initialize the amphibious landing system. The landing script launches the initial wave.
systemChat "[OVERLORD] Initiating amphibious landing operations...";
execVM "invasion_landing.sqf";

// Launch the remaining waves at fixed intervals regardless of casualties.
[_sectorId] spawn {
    params ["_operationId"];
    sleep 60;
    if ((missionNamespace getVariable ["INVASION_activeOperationId", ""]) == _operationId && {!isNil "INVASION_launchInvasion"}) then {
        systemChat "[OVERLORD] Wave 2 launching NOW!";
        call INVASION_launchInvasion;
    };
};

[_sectorId] spawn {
    params ["_operationId"];
    sleep 120;
    if ((missionNamespace getVariable ["INVASION_activeOperationId", ""]) == _operationId && {!isNil "INVASION_launchInvasion"}) then {
        systemChat "[OVERLORD] Wave 3 launching NOW!";
        call INVASION_launchInvasion;
    };
};

[_sectorId] spawn {
    params ["_operationId"];
    sleep 180;
    if ((missionNamespace getVariable ["INVASION_activeOperationId", ""]) == _operationId && {!isNil "INVASION_launchInvasion"}) then {
        systemChat "[OVERLORD] Final wave launching NOW!";
        call INVASION_launchInvasion;
    };
};

// Phase 2: Air Component
systemChat "[OVERLORD] Air support phase will begin in 25 seconds...";
[_sectorId] spawn {
    params ["_operationId"];
    sleep 25; // Wait 25 seconds after landing phase starts
    if ((missionNamespace getVariable ["INVASION_activeOperationId", ""]) == _operationId) then {
        systemChat "[OVERLORD] Initiating air support phase NOW!";
        execVM "invasion_air.sqf";
    };
};

// Phase 3: Additional phases can be added here
// systemChat "[OVERLORD] Initiating follow-up reinforcement phase...";
// execVM "invasion_reinforcements.sqf";

systemChat "[OVERLORD] All invasion phases initiated!";
systemChat "=== INVASION OVERLORD ACTIVE ===";
