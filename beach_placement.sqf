if (!isServer) exitWith {};

private _trenchMarker = "";
private _selectedCarrier = objNull;
private _nearestDistance = 0;
private _playerRange = missionNamespace getVariable ["INVASION_playerShipRange", 3000];
private _beachRange = missionNamespace getVariable ["INVASION_shipBeachRange", 3000];
private _shipClasses = [
    "Land_EF_LPD_base",
    "HAFM_ABurke",
    "HAFM_MEKO_TN",
    "HAFM_FREMM",
    "HAFM_Replenishment",
    "EF_B_LCC_MJTF_Des",
    "EF_B_LCC_SideLoad_MJTF_Des"
];

waitUntil {
    private _beachMarkers = allMapMarkers select {
        private _suffix = toArray (_x select [6]);
        (_x select [0, 6]) == "beach_" &&
        count _suffix > 0 &&
        (_suffix findIf {_x < 48 || _x > 57}) == -1
    };
    private _players = allPlayers select {isPlayer _x && {alive _x} && {!(_x isKindOf "HeadlessClient_F")}};
    private _carriers = (allMissionObjects "All") + vehicles;
    _carriers = _carriers arrayIntersect _carriers;
    private _closestPlayerDistance = 1e10;
    {
        private _carrier = _x;
        if (!isNull _carrier && {alive _carrier} && {(_shipClasses findIf {_carrier isKindOf _x}) >= 0}) then {
            private _closestBeach = "";
            private _closestBeachDistance = 1e10;
            {
                private _distance = _carrier distance2D (getMarkerPos _x);
                if (_distance < _closestBeachDistance) then {
                    _closestBeachDistance = _distance;
                    _closestBeach = _x;
                };
            } forEach _beachMarkers;
            if (_closestBeach != "" && {_closestBeachDistance <= _beachRange}) then {
                {
                    private _distance = _carrier distance2D _x;
                    if (_distance <= _playerRange && {_distance < _closestPlayerDistance}) then {
                        _closestPlayerDistance = _distance;
                        _selectedCarrier = _carrier;
                        _trenchMarker = _closestBeach;
                        _nearestDistance = _closestBeachDistance;
                    };
                } forEach _players;
            };
        };
    } forEach _carriers;
    if (isNull _selectedCarrier) then { sleep 5; };
    !isNull _selectedCarrier
};

if (markerShape _trenchMarker != "ELLIPSE") exitWith {
    systemChat format ["[BEACH TRENCH] %1 must be an ellipse marker; fortifications not spawned.", _trenchMarker];
};

private _trenchCenter = getMarkerPos _trenchMarker;
systemChat format ["[BEACH TRENCH] Selected %1, %2m from %3.", _trenchMarker, round _nearestDistance, typeOf _selectedCarrier];

private _markerSize = markerSize _trenchMarker;
private _axisA = _markerSize select 0;
private _axisB = _markerSize select 1;
private _semiMajor = _axisA;
private _trenchDirection = markerDir _trenchMarker;

// Marker size 0 follows markerDir; size 1 is perpendicular to it.
// Select the actual long ellipse axis regardless of how Eden reports its values.
if (_axisB > _axisA) then {
    _semiMajor = _axisB;
    _trenchDirection = (_trenchDirection + 90) mod 360;
};

// Apply the existing 90-degree rotation and the 180-degree fortification flip.
_trenchDirection = (_trenchDirection + 270) mod 360;

private _trenchLeft = _trenchCenter getPos [_semiMajor, _trenchDirection + 180];
private _trenchRight = _trenchCenter getPos [_semiMajor, _trenchDirection];
private _trenchDistance = _trenchLeft distance2D _trenchRight;

// Direct runtime construction only; Trencher modules are Eden-configuration objects and
// are not created during this live-game script to avoid Eden-only 3DEN callbacks.
private _trenchZOffset = -0.8;
private _trenchDepth = 0;
private _bermHeight = 0.5;
private _trenchWidth = 0.5;
private _trenchPitch = 42;
private _additionalHorizSegments = 1;

// Reproduce Trencher's lower-width trench floor on the terrain grid.
private _terrainPoints = [];
private _alongStep = 1.5;
private _crossOffsets = [-6.0, -5.0, -4.0, -3.0, -2.5, -2.0, -1.5, -1.0, 0,
                            1.0, 1.5, 2.0, 2.5, 3.0, 4.0, 5.0, 6.0];

for "_i" from 0 to round (_trenchDistance / _alongStep) do {
    private _offsetAlong = (_i * _alongStep) - (_trenchDistance / 2);
    private _alongDir = if (_offsetAlong < 0) then {_trenchDirection + 180} else {_trenchDirection};
    private _centerPoint = _trenchCenter getPos [abs _offsetAlong, _alongDir];

    {
        private _crossOffset = _x;
        private _crossDir = if (_crossOffset < 0) then {_trenchDirection + 270} else {_trenchDirection + 90};
        private _pointPos = _centerPoint getPos [abs _crossOffset, _crossDir];
        private _surface = getTerrainHeightASL _pointPos;
        private _depthAtPoint = 0;

        if (abs _crossOffset <= 1.5) then {
            _depthAtPoint = _trenchDepth;
        } else {
            if (abs _crossOffset <= 2.5) then {
                _depthAtPoint = _trenchDepth * (1 - ((abs _crossOffset - 1.5) / 1.0));
            } else {
                if (abs _crossOffset <= 4.0) then {
                    _depthAtPoint = (_bermHeight * 0.35) * (1 - ((abs _crossOffset - 2.5) / 1.5));
                };
            };
        };

        _terrainPoints pushBack [_pointPos select 0, _pointPos select 1, _surface - _depthAtPoint];
    } forEach _crossOffsets;
};

if (count _terrainPoints > 0) then {
    setTerrainHeight [_terrainPoints, false];
};

private _trenchObjects = [];
private _segmentLength = 7.5;
private _segmentCount = ceil (_trenchDistance / _segmentLength);
private _pieceDir = _trenchDirection - 90;
private _dirVector = [sin _pieceDir * cos _trenchPitch, cos _pieceDir * cos _trenchPitch, sin _trenchPitch];
private _upVector = [0,0,1];

for "_i" from 0 to (_segmentCount - 1) do {
    private _offsetAlong = ((_i + 0.5) * _segmentLength) min _trenchDistance;
    private _centerSegmentPos = _trenchLeft getPos [_offsetAlong, _trenchDirection];

    private _frontCheck = _centerSegmentPos getPos [4.077, _trenchDirection + 90];
    private _backCheck = _centerSegmentPos getPos [4.077, _trenchDirection + 270];
    private _pieceHeight = ((getTerrainHeightASL _frontCheck) min (getTerrainHeightASL _backCheck)) - 2.3 + _trenchZOffset;
    private _pieceASL = [_centerSegmentPos select 0, _centerSegmentPos select 1, _pieceHeight];

    // Main chameleon trench segment, exactly as Trencher's runtime builder creates it.
    private _mainPiece = createSimpleObject ["Peer_Trench_Straight_Long_Chameleon", _pieceASL, true];
    _mainPiece setPosWorld _pieceASL;
    _mainPiece setVectorDirAndUp [_dirVector, _upVector];
    _mainPiece setObjectTextureGlobal [0, surfaceTexture _pieceASL];
    _mainPiece setObjectMaterialGlobal [0, "A3\\Structures_F_Enoch\\Military\\Training\\Data\\ShellCrater_02_decal_F.rvmat"];
    _mainPiece hideSelection ["snow", true];
    _mainPiece enableSimulationGlobal false;
    _trenchObjects pushBack _mainPiece;

    // Trencher adds an additional horizontal segment behind the main piece.
    private _backPos2D = _centerSegmentPos getPos [8.155, _trenchDirection + 270];
    private _backPos = [_backPos2D select 0, _backPos2D select 1, (getTerrainHeightASL _backPos2D) - 2.3 + _trenchZOffset];
    private _backPiece = createSimpleObject ["Peer_Trench_Straight_Long_Chameleon", _backPos, true];
    _backPiece setPosWorld _backPos;
    _backPiece setVectorDirAndUp [_dirVector, _upVector];
    _backPiece setObjectTextureGlobal [0, surfaceTexture _backPos];
    _backPiece setObjectMaterialGlobal [0, "A3\\Structures_F_Enoch\\Military\\Training\\Data\\ShellCrater_02_decal_F.rvmat"];
    _backPiece hideSelection ["snow", true];
    _backPiece enableSimulationGlobal false;
    _trenchObjects pushBack _backPiece;

    // Barbed wire is sparse: every third trench segment on each outer face.
    {
        private _sideAngle = _x;
        private _wireOffset = if (_sideAngle == 270) then {15.0} else {9.5};

        // One dragon tooth, two staggered partners, and a short offset chain.
        for "_teethIndex" from -1 to 1 do {
            private _teethAlong = _teethIndex * 2.2;
            private _teethPosBase = _centerSegmentPos getPos [abs _teethAlong, _trenchDirection + (if (_teethAlong < 0) then {180} else {0})];
            private _teethPos = _teethPosBase getPos [11.0, _trenchDirection + _sideAngle];
            private _teethASL = [_teethPos select 0, _teethPos select 1, getTerrainHeightASL _teethPos + 0.25];
            private _teeth = createSimpleObject ["Land_DragonsTeeth_01_1x1_old_F", _teethASL, true];
            _teeth setPosWorld _teethASL;
            _teeth setDir (_trenchDirection + _sideAngle + (_teethIndex * 12));
            _teeth setVectorUp [0,0,1];
            _teeth enableSimulationGlobal false;
            _trenchObjects pushBack _teeth;
        };

        if ((_i mod 3) == 0) then {
            private _wirePos = _centerSegmentPos getPos [_wireOffset, _trenchDirection + _sideAngle];
            private _wireASL = [_wirePos select 0, _wirePos select 1, getTerrainHeightASL _wirePos + 0.65];
            private _wire = createSimpleObject ["Land_Razorwire_F", _wireASL, true];
            _wire setPosWorld _wireASL;
            _wire setDir (_trenchDirection + _sideAngle);
            _wire enableDynamicSimulation true;
            _trenchObjects pushBack _wire;
        };
    } forEach [90,270];
};

private _hqBunkers = [];
{
    private _bunkerPos = _trenchLeft getPos [_trenchDistance * _x, _trenchDirection];
    private _hqBunker = createVehicle ["Land_Bunker_01_HQ_F", _bunkerPos, [], 0, "CAN_COLLIDE"];
    _hqBunker setDir _trenchDirection;
    _trenchObjects pushBack _hqBunker;
    _hqBunkers pushBack _hqBunker;
} forEach [1/3, 2/3];

private _fortificationVehicleClasses = [
    "O_APC_Wheeled_02_rcws_v2_F",
    "EF_O_Gyra_Armed_OPF",
    "EF_O_Gyra_Mortar_OPF",
    "EF_O_Gyra_Antiair_OPF",
    "O_MBT_04_cannon_F"
] select {isClass (configFile >> "CfgVehicles" >> _x)};
private _fortificationVehicles = [];

for "_vehicleIndex" from 0 to 2 do {
    if (count _fortificationVehicleClasses == 0) exitWith {
        systemChat "[BEACH TRENCH] Not enough available vehicle classes to spawn three vehicles.";
    };
    private _classIndex = floor random (count _fortificationVehicleClasses);
    private _vehicleClass = _fortificationVehicleClasses deleteAt _classIndex;
    private _along = _trenchDistance * ((_vehicleIndex + 0.2 + random 0.6) / 3);
    private _linePos = _trenchRight getPos [_along, _trenchDirection + 180];
    private _vehiclePos = _linePos getPos [30, _trenchDirection + 270];
    private _vehicle = createVehicle [_vehicleClass, _vehiclePos, [], 0, "NONE"];
    _vehicle setDir (_trenchDirection + 90);
    createVehicleCrew _vehicle;
    _fortificationVehicles pushBack _vehicle;
};

INVASION_beachTrenchController = objNull;
INVASION_beachTrenchPieces = [];
INVASION_beachTrenchObjects = _trenchObjects;
INVASION_beachTrenchMarker = _trenchMarker;
INVASION_primaryBeach = _trenchMarker;
INVASION_selectedCarrier = _selectedCarrier;
publicVariable "INVASION_primaryBeach";
publicVariable "INVASION_selectedCarrier";
INVASION_beachFortificationVehicles = _fortificationVehicles;
INVASION_beachHQBunker = _hqBunkers select 0;
INVASION_beachHQBunkers = _hqBunkers;

systemChat format ["[BEACH TRENCH] Rebuilt two-sided trench on %1: semi-major %2m, axis %3 deg, mesh/back mesh, frames, wire and dragons teeth.",
    _trenchMarker, round _semiMajor, round _trenchDirection];

// Fortify the trench centerline with randomized CSAT troops and high XM312/HMG turrets.
private _trenchUnits = [];
private _trenchVehicles = [];

private _riflemanCount = 12;
private _autoriflemanCount = 8;
private _turretCount = 3;
private _slotCount = _riflemanCount + _autoriflemanCount + _turretCount;
private _garrisonOffsets = [];
for "_slotIndex" from 0 to (_slotCount - 1) do {
    _garrisonOffsets pushBack ((_slotIndex + 0.5) / _slotCount);
};
_garrisonOffsets = _garrisonOffsets call BIS_fnc_arrayShuffle;

private _eastGroup = createGroup [east, true];
if (isNull _eastGroup) then {_eastGroup = createGroup east;};

// Riflemen.
for "_i" from 1 to _riflemanCount do {
    private _fraction = _garrisonOffsets select (_i - 1);
    private _spawnPos2D = (_trenchLeft getPos [(_trenchDistance * _fraction), _trenchDirection]) getPos [5, _trenchDirection + 270];
    private _spawnASL = getTerrainHeightASL _spawnPos2D;
    private _spawnPos = [_spawnPos2D select 0, _spawnPos2D select 1, _spawnASL + 0.10];

    private _rifleman = _eastGroup createUnit ["O_Soldier_F", ASLToATL _spawnPos, [], 1.5, "NONE"];
    if (!isNull _rifleman) then {
        _rifleman setPosASL _spawnPos;
        _rifleman setDir ((_trenchDirection + 180) mod 360);
        _rifleman setUnitPos "MIDDLE";
        _rifleman setVariable ["INVASION_allowProne", false, true];
        _rifleman setVariable ["INVASION_guardPosASL", _spawnPos, true];
        _trenchUnits pushBack _rifleman;
    };
};

// XM312/HMG high turrets.
for "_turretIndex" from 0 to (_turretCount - 1) do {
private _turretFraction = _garrisonOffsets select (_riflemanCount + _turretIndex);
private _turretPos2D = (_trenchLeft getPos [(_trenchDistance * _turretFraction), _trenchDirection]) getPos [5, _trenchDirection + 270];
private _turretASL = getTerrainHeightASL _turretPos2D;
private _turretPos = [_turretPos2D select 0, _turretPos2D select 1, _turretASL + 0.10];

private _turret = objNull;
if (isClass (configFile >> "CfgVehicles" >> "O_HMG_01_high_F")) then {
    _turret = createVehicle ["O_HMG_01_high_F", ASLToATL _turretPos, [], 0, "CAN_COLLIDE"];
} else {
    _turret = createVehicle ["O_HMG_01_F", ASLToATL _turretPos, [], 0, "CAN_COLLIDE"];
};

if (!isNull _turret) then {
    _turret setPosASL _turretPos;
    _turret setDir ((_trenchDirection + 180) mod 360);
    _turret setVectorUp [0,0,1];

    private _gunner = _eastGroup createUnit ["O_support_MG_F", ASLToATL _turretPos, [], 1.5, "NONE"];
    if (!isNull _gunner) then {
        _gunner setPosASL _turretPos;
        _gunner assignAsGunner _turret;
        _gunner moveInGunner _turret;
        _gunner setVariable ["INVASION_guardPosASL", _turretPos, true];
        _trenchUnits pushBack _gunner;
    };
    _trenchVehicles pushBack _turret;
};
};

// Autoriflemen.
for "_i" from 1 to _autoriflemanCount do {
    private _positionIndex = _riflemanCount + _turretCount + _i - 1;
    private _fraction = _garrisonOffsets select _positionIndex;
    private _spawnPos2D = (_trenchLeft getPos [(_trenchDistance * _fraction), _trenchDirection]) getPos [5, _trenchDirection + 270];
    private _spawnASL = getTerrainHeightASL _spawnPos2D;
    private _spawnPos = [_spawnPos2D select 0, _spawnPos2D select 1, _spawnASL + 0.10];

    private _autorifleman = _eastGroup createUnit ["O_Soldier_AR_F", ASLToATL _spawnPos, [], 1.5, "NONE"];
    if (!isNull _autorifleman) then {
        _autorifleman setPosASL _spawnPos;
        _autorifleman setDir ((_trenchDirection + 180) mod 360);
        _autorifleman setUnitPos "MIDDLE";
        _autorifleman setVariable ["INVASION_allowProne", false, true];
        _autorifleman setVariable ["INVASION_guardPosASL", _spawnPos, true];
        _trenchUnits pushBack _autorifleman;
    };
};

INVASION_beachTrenchUnits = _trenchUnits;
INVASION_beachTrenchVehicles = _trenchVehicles;
systemChat format ["[BEACH TRENCH] Spawned %1 CSAT infantry and %2 HMG turret(s).",
    count _trenchUnits, count _trenchVehicles];

// Guard monitor: allow aiming/turning, but stop drift away from assigned positions.
[_trenchUnits] spawn {
    params ["_units"];

    while {true} do {
        {
            if (!isNull _x && alive _x && vehicle _x == _x) then {
                private _guardPos = _x getVariable ["INVASION_guardPosASL", getPosASL _x];

                if (_x getVariable ["INVASION_allowProne", true] isEqualTo false) then {
                    _x setUnitPos "MIDDLE";
                };

                if ((_x distance2D ASLToATL _guardPos) > 4) then {
                    _x doMove ASLToATL _guardPos;
                };

                private _targets = (nearestObjects [_x, ["CAManBase", "Car", "Tank", "Air", "Ship"], 350]) select {
                    alive _x && side _x == west
                };

                if (count _targets > 0) then {
                    private _target = _targets select 0;
                    _x doWatch _target;
                    _x reveal [_target, 4];
                };
            };
        } forEach _units;

        sleep 3;
    };
};
