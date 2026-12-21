/*
    Amphibious Invasion System - Carrier Detection Module
    Author: GitHub Copilot
    Date: 2026-01-24
    
    Description: Uses the selected CSAT ship as the amphibious invasion spawn point.
*/

if (!isServer) exitWith { systemChat "[INVASION] Run the landing script on the server."; };
if (isNil "CSAT_INVASION_primaryBeach" || {!(CSAT_INVASION_primaryBeach in allMapMarkers)}) exitWith {
    systemChat "[INVASION] No selected beach. Run csat_invasion_overlord.sqf first.";
};
if (isNil "CSAT_INVASION_selectedCarrier" || {isNull CSAT_INVASION_selectedCarrier} || {!alive CSAT_INVASION_selectedCarrier}) exitWith {
    systemChat "[INVASION] No active invasion ship. Run csat_invasion_overlord.sqf first.";
};
private _operationId = missionNamespace getVariable ["CSAT_INVASION_activeOperationId", ""];
if (_operationId == "") exitWith { systemChat "[INVASION] No active invasion."; };

// Global variables for invasion system
CSAT_INVASION_carriers = [];
if (isNil "CSAT_INVASION_waveHistory") then { CSAT_INVASION_waveHistory = []; };
if (isNil "CSAT_INVASION_debugEnabled") then { CSAT_INVASION_debugEnabled = true; };
CSAT_INVASION_debugMarkers = [];
if (isNil "CSAT_INVASION_spawnedUnits") then { CSAT_INVASION_spawnedUnits = []; };
if (isNil "CSAT_INVASION_spawnedVehicles") then { CSAT_INVASION_spawnedVehicles = []; };

/*
    Function: CSAT_INVASION_findCarriers
    Description: Scans the entire map for aircraft carriers
    Returns: Array of carrier objects
*/
CSAT_INVASION_findCarriers = {
    if (isNil "CSAT_INVASION_selectedCarrier" || {isNull CSAT_INVASION_selectedCarrier} || {!alive CSAT_INVASION_selectedCarrier}) exitWith { [] };
    [CSAT_INVASION_selectedCarrier]
};

/*
    Function: CSAT_INVASION_getCarrierInfo
    Description: Gets detailed information about a carrier including distance from the beach
    Parameters: _carrier - The carrier object
    Returns: Array [carrier, position, distance, typeOf]
*/
CSAT_INVASION_getCarrierInfo = {
    params ["_carrier"];
    
    private _pos = getPos _carrier;
    private _distance = (getMarkerPos CSAT_INVASION_primaryBeach) distance2D _carrier;
    private _type = typeOf _carrier;
    
    [_carrier, _pos, _distance, _type]
};

/*
    Function: CSAT_INVASION_createDebugMarkers
    Description: Creates map markers for all found carriers
*/
CSAT_INVASION_createDebugMarkers = {
    // Clear existing markers
    {
        deleteMarker _x;
    } forEach CSAT_INVASION_debugMarkers;
    CSAT_INVASION_debugMarkers = [];
    
    // Create new markers for each carrier
    {
        private _markerName = format ["csat_invasion_carrier_%1", _forEachIndex];
        private _marker = createMarker [_markerName, getPos _x];
        _marker setMarkerType "o_naval";
        _marker setMarkerSize [1, 1];
        _marker setMarkerColor "ColorRed";
        _marker setMarkerText format ["Carrier %1 (%2m from beach)", _forEachIndex + 1, round ((getMarkerPos CSAT_INVASION_primaryBeach) distance2D _x)];
        
        CSAT_INVASION_debugMarkers pushBack _markerName;
        
        if (CSAT_INVASION_debugEnabled) then {
            systemChat format ["[INVASION] Created debug marker for carrier %1", _forEachIndex + 1];
        };
    } forEach CSAT_INVASION_carriers;
};

/*
    Function: CSAT_INVASION_showCarrierInfo
    Description: Displays detailed information about all carriers
*/
CSAT_INVASION_showCarrierInfo = {
    systemChat "=== INVASION CARRIER REPORT ===";
    
    if (count CSAT_INVASION_carriers == 0) then {
        systemChat "[INVASION] No carriers found on the map!";
        systemChat "[INVASION] No eligible CSAT ship is available.";
    } else {
        {
            private _info = [_x] call CSAT_INVASION_getCarrierInfo;
            _info params ["_carrier", "_pos", "_distance", "_type"];
            
            systemChat format ["[INVASION] Carrier %1:", _forEachIndex + 1];
            systemChat format ["  Type: %1", _type];
            systemChat format ["  Position: [%1, %2, %3]", _pos select 0, _pos select 1, _pos select 2];
            systemChat format ["  Distance from beach: %1 meters", round _distance];
            systemChat format ["  Object ID: %1", _carrier];
            systemChat "---";
        } forEach CSAT_INVASION_carriers;
        
        systemChat format ["[INVASION] Total carriers available for invasion: %1", count CSAT_INVASION_carriers];
    };
    
    systemChat "=== END REPORT ===";
};

/*
    Function: CSAT_INVASION_updateDistances
    Description: Updates carrier distances and marker texts (useful for continuous monitoring)
*/
CSAT_INVASION_updateDistances = {
    {
        private _distance = (getMarkerPos CSAT_INVASION_primaryBeach) distance2D _x;
        private _markerName = format ["csat_invasion_carrier_%1", _forEachIndex];
        _markerName setMarkerText format ["Carrier %1 (%2m from beach)", _forEachIndex + 1, round _distance];
    } forEach CSAT_INVASION_carriers;
};

/*
    Function: CSAT_INVASION_getPlayerSideSpawnPos
    Description: Calculates spawn positions on the side of the carrier facing the selected beach
    Parameters: _carrier - The carrier object, _distance - Distance from carrier to spawn
    Returns: Array of spawn positions
*/
CSAT_INVASION_getPlayerSideSpawnPos = {
    params ["_carrier", "_distance"];
    
    private _carrierPos = getPos _carrier;
    private _playerPos = getMarkerPos CSAT_INVASION_primaryBeach;
    
    // Calculate direction from carrier to player
    private _dirToPlayer = _carrierPos getDir _playerPos;
    
    // Create spawn positions spread in an arc on player's side
    private _spawnPositions = [];
    private _baseAngles = [-50, -30, -10, 10, 30, 50];
    
    {
        private _spawnAngle = _dirToPlayer + _x;
        private _spawnPos = _carrierPos getPos [_distance, _spawnAngle];
        
        // Ensure spawn position is over water (set Z to 0)
        _spawnPos set [2, 0];
        _spawnPositions pushBack _spawnPos;
        
        if (CSAT_INVASION_debugEnabled) then {
            systemChat format ["[INVASION] Calculated spawn position %1: %2 (angle: %3°)", _forEachIndex + 1, _spawnPos, _spawnAngle];
        };
    } forEach _baseAngles;
    
    _spawnPositions
};

/*
    Function: CSAT_INVASION_createNATOSquad
    Description: Creates a CSAT infantry squad
    Parameters: _spawnPos - Position to spawn the squad
    Returns: Group object
*/
CSAT_INVASION_createNATOSquad = {
    params ["_spawnPos", ["_squadSize", 8, [0]]];

    private _group = createGroup [east, true];
    private _unitTypes = [
        "O_Soldier_SL_F",
        "O_medic_F",
        "O_Soldier_AR_F",
        "O_Soldier_AT_F",
        "O_soldier_M_F",
        "O_Soldier_LAT_F",
        "O_Soldier_AR_F",
        "O_Soldier_F"
    ];

    private _countToSpawn = (_squadSize min count _unitTypes) max 1;
    for "_i" from 0 to (_countToSpawn - 1) do {
        private _unit = _group createUnit [_unitTypes select _i, _spawnPos, [], 0, "NONE"];
        _unit setSkill ["aimingAccuracy", 0.3 + random 0.4];
        _unit setSkill ["spotDistance", 0.4 + random 0.3];
        _unit setSkill ["spotTime", 0.3 + random 0.3];
        _unit setSkill ["courage", 0.6 + random 0.4];
        CSAT_INVASION_spawnedUnits pushBack _unit;
    };

    if (CSAT_INVASION_debugEnabled) then {
        systemChat format ["[INVASION] Created CSAT squad with %1 units at %2", count units _group, _spawnPos];
    };

    _group
};

/*
    Function: CSAT_INVASION_spawnBoatWithSquad
    Description: Spawns a boat with a CSAT squad and gives them waypoints to the selected beach
    Parameters: _spawnPos - Position to spawn the boat
    Returns: Array [vehicle, group]
*/
CSAT_INVASION_spawnBoatWithSquad = {
    params ["_spawnPos", ["_squadSize", 8, [0]]];

    private _boat = createVehicle ["O_Boat_Armed_01_hmg_F", _spawnPos, [], 0, "CAN_COLLIDE"];
    _boat setDir (getPos _boat getDir (getMarkerPos CSAT_INVASION_primaryBeach));
    CSAT_INVASION_spawnedVehicles pushBack _boat;

    private _group = [_spawnPos, _squadSize] call CSAT_INVASION_createNATOSquad;
    private _infantry = +units _group;

    private _driver = _group createUnit ["O_crew_F", _spawnPos, [], 0, "NONE"];
    private _gunner = _group createUnit ["O_crew_F", _spawnPos, [], 0, "NONE"];

    _driver assignAsDriver _boat;
    _driver moveInDriver _boat;
    _gunner assignAsGunner _boat;
    _gunner moveInGunner _boat;

    private _crew = [_driver, _gunner];
    CSAT_INVASION_spawnedUnits append _crew;
    private _protected = [_boat] + _infantry + _crew;
    { if (!isNull _x) then { _x allowDamage false; }; } forEach _protected;
    [_protected] spawn {
        params ["_protected"];
        sleep 30;
        { if (!isNull _x) then { _x allowDamage true; }; } forEach _protected;
    };

    {
        if (alive _x) then {
            _x assignAsCargo _boat;
            _x moveInCargo _boat;
        };
    } forEach _infantry;
    
    private _beachPos = getMarkerPos CSAT_INVASION_primaryBeach;
    
    // Create waypoint to nearest beach (for boat to reach shore)
    private _shoreDistance = 50; // Distance from beach marker where boat should stop
    private _randomDistance = 20 + random 30; // 20-50 meters from beach center
    private _randomAngle = random 360;
    private _randomBeachPos = _beachPos getPos [_randomDistance, _randomAngle];
    private _unloadPos = _randomBeachPos getPos [_shoreDistance, _randomBeachPos getDir _spawnPos];
    
    // First waypoint: approach the beach without automatically disembarking
    private _wp1 = _group addWaypoint [_unloadPos, 0];
    _wp1 setWaypointType "MOVE";
    _wp1 setWaypointSpeed "FULL";
    _wp1 setWaypointBehaviour "COMBAT";
    _wp1 setWaypointFormation "WEDGE";
    _wp1 setWaypointCompletionRadius 10;
    
    // Second waypoint: Infantry move to beach marker center after getting out
    private _wp2 = _group addWaypoint [_beachPos, 0];
    _wp2 setWaypointType "MOVE";
    _wp2 setWaypointSpeed "FULL";
    _wp2 setWaypointBehaviour "COMBAT";
    _wp2 setWaypointFormation "WEDGE";
    _wp2 setWaypointCompletionRadius 5;
    
    [_boat, _group, _wp2] spawn {
        params ["_boat", "_group", "_beachWaypoint"];

        private _bounds = boundingBoxReal _boat;
        private _min = _bounds select 0;
        private _max = _bounds select 1;
        private _landPos = [];
        waitUntil {
            sleep 1;
            if (!isNull _boat && {alive _boat} && {!isNull _group}) then {
                {
                    private _point = _boat modelToWorld _x;
                    if (!surfaceIsWater _point) exitWith { _landPos = _point; };
                } forEach [
                    [0, 0, 0],
                    [0, _max select 1, 0],
                    [0, _min select 1, 0],
                    [_min select 0, 0, 0],
                    [_max select 0, 0, 0],
                    [_min select 0, _max select 1, 0],
                    [_max select 0, _max select 1, 0],
                    [_min select 0, _min select 1, 0],
                    [_max select 0, _min select 1, 0]
                ];
            };
            isNull _boat || {!alive _boat} || {isNull _group} || {count _landPos > 0}
        };
        if (isNull _boat || {!alive _boat} || {isNull _group}) exitWith {};

        {
            if (alive _x && vehicle _x == _boat) then {
                unassignVehicle _x;
                [_x] orderGetIn false;
                moveOut _x;
                _x setPosATL [_landPos select 0, _landPos select 1, 0.1];
            };
        } forEach (units _group);

        _group setCurrentWaypoint _beachWaypoint;
        systemChat "[INVASION] Boat reached land; squad disembarked.";
    };
    
    if (CSAT_INVASION_debugEnabled) then {
        systemChat format ["[INVASION] Spawned boat %1 with squad at %2", typeOf _boat, _spawnPos];
    };
    
    [_boat, _infantry, _crew]
};

/*
    Function: CSAT_INVASION_launchInvasion
    Description: Launches the amphibious invasion from all carriers
*/
CSAT_INVASION_launchInvasion = {
    if ((missionNamespace getVariable ["CSAT_INVASION_activeOperationId", ""]) == "") exitWith { false };
    if (count CSAT_INVASION_carriers == 0) exitWith {
        systemChat "[INVASION] ERROR: No carriers found! Cannot launch invasion.";
        false
    };

    private _boatRecords = [];
    private _apcRecords = [];
    private _aavRecords = [];

    systemChat "[INVASION] Launching amphibious invasion wave!";

    {
        private _carrier = _x;
        private _spawnDistance = 300;
        private _spawnPositions = [_carrier, _spawnDistance] call CSAT_INVASION_getPlayerSideSpawnPos;

        private _boatSizes = [8, 8, 8, 8, 8, 8];

        {
            private _index = _forEachIndex;
            if (_index < count _spawnPositions) then {
                private _record = [_spawnPositions select _index, _x] call CSAT_INVASION_spawnBoatWithSquad;
                _boatRecords pushBack _record;
                systemChat format ["[INVASION] Landing boat %1 deployed with %2 soldiers", _index + 1, _x];
            };
        } forEach _boatSizes;

    } forEach CSAT_INVASION_carriers;

    CSAT_INVASION_waveHistory pushBack [_boatRecords, _apcRecords, _aavRecords];
    systemChat format ["[INVASION] Wave complete: %1 attack boats deployed.", count _boatRecords];
    true
};

/*
    Function: CSAT_INVASION_clearInvasion
    Description: Cleans up all spawned invasion units and vehicles
*/
CSAT_INVASION_clearInvasion = {
    systemChat "[INVASION] Clearing invasion forces...";
    
    // Delete all spawned vehicles
    {
        if (!isNull _x) then {
            deleteVehicle _x;
        };
    } forEach CSAT_INVASION_spawnedVehicles;
    
    // Delete all spawned units
    {
        if (!isNull _x) then {
            deleteVehicle _x;
        };
    } forEach CSAT_INVASION_spawnedUnits;
    
    CSAT_INVASION_spawnedVehicles = [];
    CSAT_INVASION_spawnedUnits = [];
    
    systemChat format "[INVASION] Invasion forces cleared!";
};

/*
    Main Execution
*/
systemChat "[INVASION] Initializing amphibious invasion system...";

// Find all carriers on the map
CSAT_INVASION_carriers = call CSAT_INVASION_findCarriers;

// Create debug markers if debug is enabled
if (CSAT_INVASION_debugEnabled) then {
    call CSAT_INVASION_createDebugMarkers;
};

// Show initial carrier information
call CSAT_INVASION_showCarrierInfo;

// Set up periodic distance updates (every 5 seconds)
if (CSAT_INVASION_debugEnabled) then {
    [_operationId] spawn {
        params ["_operationId"];
        while {(missionNamespace getVariable ["CSAT_INVASION_activeOperationId", ""]) == _operationId} do {
            sleep 5;
            call CSAT_INVASION_updateDistances;
        };
    };
    
    systemChat "[INVASION] Debug mode active - carrier distances will update every 5 seconds.";
    systemChat "[INVASION] Use 'call CSAT_INVASION_showCarrierInfo' to display detailed carrier information.";
    systemChat "[INVASION] Use 'call CSAT_INVASION_createDebugMarkers' to refresh debug markers.";
    systemChat "[INVASION] Use 'call CSAT_INVASION_launchInvasion' to start the amphibious assault!";
    systemChat "[INVASION] Use 'call CSAT_INVASION_clearInvasion' to clear all invasion forces.";
};

systemChat "[INVASION] Carrier detection system initialized successfully!";

// Auto-launch invasion after initialization
if (count CSAT_INVASION_carriers > 0) then {
    systemChat "[INVASION] Auto-launching invasion in 3 seconds...";
    [_operationId] spawn {
        params ["_operationId"];
        sleep 3;
        if ((missionNamespace getVariable ["CSAT_INVASION_activeOperationId", ""]) == _operationId) then {
            call CSAT_INVASION_launchInvasion;
        };
    };
} else {
    systemChat "[INVASION] No carriers found - invasion cannot be launched automatically.";
    systemChat "[INVASION] Place an eligible CSAT ship near a beach and try again.";
};

