if (!isServer) exitWith { systemChat "[CSAT OVERLORD] Run this script on the server."; };
if ((missionNamespace getVariable ["CSAT_INVASION_activeOperationId", ""]) != "" || {missionNamespace getVariable ["CSAT_INVASION_overlordPending", false]}) exitWith {
    systemChat "[CSAT OVERLORD] An operation is already active or waiting.";
};

CSAT_INVASION_overlordPending = true;
private _virtualizationTime = time + 600;
CSAT_INVASION_primaryBeach = "";
CSAT_INVASION_beachTrenchMarker = "";
CSAT_INVASION_selectedCarrier = objNull;
systemChat "[CSAT OVERLORD] Waiting for a player near an eligible CSAT ship and beach.";
private _placement = [] execVM "csat_beach_placement.sqf";
waitUntil {sleep 0.1; scriptDone _placement};
CSAT_INVASION_overlordPending = false;

if (CSAT_INVASION_primaryBeach == "" || {CSAT_INVASION_primaryBeach != CSAT_INVASION_beachTrenchMarker} || {isNull CSAT_INVASION_selectedCarrier} || {!alive CSAT_INVASION_selectedCarrier}) exitWith {
    systemChat "[CSAT OVERLORD] Beach placement failed; invasion aborted.";
};

private _beachPos = getMarkerPos CSAT_INVASION_primaryBeach;
private _operationId = format ["CSAT_INVASION_beachSector_%1_%2", floor (diag_tickTime * 1000), floor (random 1000000)];
private _sector = createMarker [_operationId, _beachPos];
_sector setMarkerShape "ELLIPSE";
_sector setMarkerSize (getMarkerSize CSAT_INVASION_primaryBeach);
_sector setMarkerDir (markerDir CSAT_INVASION_primaryBeach);
_sector setMarkerBrush "Border";
_sector setMarkerColor "ColorBlue";
_sector setMarkerText "Defend the beach head";

[west, _operationId, ["Defend the beach head against the CSAT assault for two minutes.", "Defend the beach head", ""], _beachPos, "ASSIGNED", 1, true, "defend", true] call BIS_fnc_taskCreate;
CSAT_INVASION_activeOperationId = _operationId;
CSAT_INVASION_waveHistory = [];
CSAT_INVASION_spawnedUnits = [];
CSAT_INVASION_spawnedVehicles = [];

[_virtualizationTime, _operationId] spawn {
    params ["_virtualizationTime", "_operationId"];
    sleep ((_virtualizationTime - time) max 0);

    if (isNil "TWS_fnc_virtualizeGroupServer" || {isNil "ALIVE_profileHandler"}) exitWith {
        diag_log format ["[CSAT OVERLORD] Global virtualization skipped for %1: virtualization function or ALiVE profile handler unavailable.", _operationId];
    };

    private _attempted = 0;
    {
        private _group = _x;
        private _members = units _group;
        private _leader = leader _group;

        if (!isNull _leader && {alive _leader} && {local _leader} &&
            {side _group in [west, east]} &&
            {!(_group getVariable ["TWS_DoNotVirtualize", false])} &&
            {(_members findIf {
                isPlayer _x ||
                {_x getVariable ["TWS_DoNotVirtualize", false]} ||
                {_x getVariable ["ALIVE_profileIgnore", false]} ||
                {_x getVariable ["ALiVE_SYS_PROFILE_IGNORE", false]}
            }) < 0}) then {

            private _vehicles = [];
            {
                if (vehicle _x != _x) then {
                    _vehicles pushBackUnique (vehicle _x);
                };
            } forEach _members;

            private _unsafe = _vehicles findIf {
                private _vehicle = _x;
                _vehicle isKindOf "Air" ||
                {_vehicle isKindOf "StaticWeapon"} ||
                {(_vehicle getVariable ["profileID", ""]) != ""} ||
                {(crew _vehicle findIf {
                    isPlayer _x || {!(_x in _members)}
                }) >= 0}
            };

            if (_unsafe < 0) then {
                _attempted = _attempted + 1;
                [_leader] call TWS_fnc_virtualizeGroupServer;
            };
        };
    } forEach allGroups;
    diag_log format ["[CSAT OVERLORD] Global virtualization pass for %1 attempted %2 groups.", _operationId, _attempted];
};

[_operationId, _sector] spawn {
    params ["_operationId", "_sector"];
    sleep 120;
    if ((missionNamespace getVariable ["CSAT_INVASION_activeOperationId", ""]) == _operationId) then {
        CSAT_INVASION_activeOperationId = "";
        if (!isNil "CSAT_INVASION_airStrikeHandle") then {
            if !(scriptDone CSAT_INVASION_airStrikeHandle) then { terminate CSAT_INVASION_airStrikeHandle; };
        };
        [_operationId, "SUCCEEDED", true] call BIS_fnc_taskSetState;
        deleteMarker _sector;
        systemChat "[CSAT OVERLORD] Beach head defended. Further waves and strikes stopped.";
    };
};

[] execVM "csat_invasion_landing.sqf";
{
    [_operationId, _x] spawn {
        params ["_operationId", "_delay"];
        sleep _delay;
        if ((missionNamespace getVariable ["CSAT_INVASION_activeOperationId", ""]) == _operationId && {!isNil "CSAT_INVASION_launchInvasion"}) then {
            call CSAT_INVASION_launchInvasion;
        };
    };
} forEach [40, 80];

[_operationId] spawn {
    params ["_operationId"];
    sleep 25;
    if ((missionNamespace getVariable ["CSAT_INVASION_activeOperationId", ""]) == _operationId) then {
        [] execVM "csat_invasion_air.sqf";
    };
};