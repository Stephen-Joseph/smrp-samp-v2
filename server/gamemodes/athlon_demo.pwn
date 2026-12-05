#include <open.mp>

#define CITY_ACCENT (0xFFAE60FF)
#define CITY_TEXT   (0xE6EDF3FF)
#define CITY_ERROR  (0xFF8B8BFF)

#define GARAGE_X (2495.25)
#define GARAGE_Y (-1687.1)
#define GARAGE_Z (13.52)

enum
{
    DIALOG_GARAGE = 1000,
    DIALOG_CARS,
    DIALOG_PHONE,
    DIALOG_SMS_RECIPIENT,
    DIALOG_SMS_BODY,
    DIALOG_PHONE_ABOUT
};

static const CarModels[] = {400, 560, 562};
static const CarNames[][] = {"Landstalker", "Sultan", "Elegy"};
static const Float:ParkingBays[][] =
{
    {2486.0, -1664.4, 13.4},
    {2491.0, -1664.4, 13.4},
    {2496.0, -1664.4, 13.4},
    {2501.0, -1664.4, 13.4},
    {2506.0, -1664.4, 13.4},
    {2511.0, -1664.4, 13.4}
};

new PlayerCar[MAX_PLAYERS];
new SessionID[MAX_PLAYERS];
new MessageRecipient[MAX_PLAYERS];
new RecipientSession[MAX_PLAYERS];
new LastMessageAt[MAX_PLAYERS];
new bool:HasSentMessage[MAX_PLAYERS];
new bool:HasWaypoint[MAX_PLAYERS];

main() {}

public OnGameModeInit()
{
    SetGameModeText("Athlon City demo");
    AddPlayerClass(23, GARAGE_X, GARAGE_Y, GARAGE_Z, 0.0, WEAPON_FIST, 0, WEAPON_FIST, 0, WEAPON_FIST, 0);
    return 1;
}

public OnPlayerConnect(playerid)
{
    SessionID[playerid]++;
    MessageRecipient[playerid] = INVALID_PLAYER_ID;
    HasSentMessage[playerid] = false;
    HasWaypoint[playerid] = false;
    SendClientMessage(playerid, CITY_ACCENT, "Athlon City | Use /garage or /phone after spawning.");
    return 1;
}

public OnPlayerDisconnect(playerid, reason)
{
    if (PlayerCar[playerid] != 0)
    {
        DestroyVehicle(PlayerCar[playerid]);
        PlayerCar[playerid] = 0;
    }
    return 1;
}

public OnPlayerStateChange(playerid, PLAYER_STATE:newstate, PLAYER_STATE:oldstate)
{
    if (newstate != PLAYER_STATE_DRIVER)
    {
        return 1;
    }

    new vehicleid = GetPlayerVehicleID(playerid);
    for (new owner = 0; owner < MAX_PLAYERS; owner++)
    {
        if (PlayerCar[owner] == vehicleid && owner != playerid)
        {
            RemovePlayerFromVehicle(playerid, true);
            SendClientMessage(playerid, CITY_ERROR, "This car belongs to another player.");
            break;
        }
    }
    return 1;
}

public OnPlayerCommandText(playerid, cmdtext[])
{
    if (strcmp(cmdtext, "/garage", true) == 0)
    {
        if (!IsPlayerSpawned(playerid))
        {
            return SendClientMessage(playerid, CITY_ERROR, "Spawn before opening your garage.");
        }
        return ShowPlayerDialog(playerid, DIALOG_GARAGE, DIALOG_STYLE_LIST,
            "{FFAE60}Athlon Garage", "Choose a car\nLocate my car\nReturn my car",
            "Select", "Close");
    }
    if (strcmp(cmdtext, "/phone", true) == 0)
    {
        if (!IsPlayerSpawned(playerid))
        {
            return SendClientMessage(playerid, CITY_ERROR, "Spawn before opening your phone.");
        }
        MessageRecipient[playerid] = INVALID_PLAYER_ID;
        return ShowPlayerDialog(playerid, DIALOG_PHONE, DIALOG_STYLE_TABLIST,
            "{FFAE60}Athlon Phone", "{FFFFFF}Messages\tSend a text\nGPS\tRoute to the garage\nMy number\tShow player ID",
            "Open", "Close");
    }
    return 0;
}

public OnDialogResponse(playerid, dialogid, response, listitem, inputtext[])
{
    if (dialogid < DIALOG_GARAGE || dialogid > DIALOG_PHONE_ABOUT)
    {
        return 0;
    }
    if (!response || !IsPlayerSpawned(playerid))
    {
        return 1;
    }

    switch (dialogid)
    {
        case DIALOG_GARAGE:
        {
            switch (listitem)
            {
                case 0:
                {
                    return ShowPlayerDialog(playerid, DIALOG_CARS, DIALOG_STYLE_LIST,
                        "{FFAE60}Choose a car", "Landstalker\nSultan\nElegy", "Take out", "Close");
                }
                case 1: return LocateCar(playerid);
                case 2: return ReturnCar(playerid);
            }
        }
        case DIALOG_CARS:
        {
            if (listitem >= 0 && listitem < sizeof CarModels)
            {
                return TakeOutCar(playerid, listitem);
            }
        }
        case DIALOG_PHONE:
        {
            switch (listitem)
            {
                case 0:
                {
                    return ShowPlayerDialog(playerid, DIALOG_SMS_RECIPIENT, DIALOG_STYLE_INPUT,
                        "{FFAE60}New message", "Enter the recipient's online player ID.",
                        "Next", "Cancel");
                }
                case 1:
                {
                    SetWaypoint(playerid, GARAGE_X, GARAGE_Y, GARAGE_Z);
                    return SendClientMessage(playerid, CITY_ACCENT, "GPS | A waypoint to the garage is set.");
                }
                case 2:
                {
                    new body[96];
                    format(body, sizeof body, "Your session number is %d. Share it with another online player.", playerid);
                    return ShowPlayerDialog(playerid, DIALOG_PHONE_ABOUT, DIALOG_STYLE_MSGBOX,
                        "{FFAE60}My number", body, "Close", "");
                }
            }
        }
        case DIALOG_SMS_RECIPIENT: return SetRecipient(playerid, inputtext);
        case DIALOG_SMS_BODY: return SendTextMessage(playerid, inputtext);
    }
    return 1;
}

stock bool:ParkingBayFree(bay, ignoredVehicle)
{
    for (new playerid = 0; playerid < MAX_PLAYERS; playerid++)
    {
        new car = PlayerCar[playerid];
        if (car != 0 && car != ignoredVehicle &&
            GetVehicleDistanceFromPoint(car, ParkingBays[bay][0], ParkingBays[bay][1], ParkingBays[bay][2]) < 4.5)
        {
            return false;
        }
    }
    return true;
}

stock bool:VehicleOccupied(vehicleid)
{
    for (new playerid = 0; playerid < MAX_PLAYERS; playerid++)
    {
        if (IsPlayerConnected(playerid) && GetPlayerVehicleID(playerid) == vehicleid)
        {
            return true;
        }
    }
    return false;
}

stock TakeOutCar(playerid, selection)
{
    if (GetPlayerVirtualWorld(playerid) != 0 || GetPlayerInterior(playerid) != 0 ||
        !IsPlayerInRangeOfPoint(playerid, 35.0, GARAGE_X, GARAGE_Y, GARAGE_Z) ||
        IsPlayerInAnyVehicle(playerid))
    {
        return SendClientMessage(playerid, CITY_ERROR, "Visit the garage on foot to take out a car. Use /phone for GPS.");
    }

    new previous = PlayerCar[playerid];
    if (previous != 0 && VehicleOccupied(previous))
    {
        return SendClientMessage(playerid, CITY_ERROR, "Your current car must be empty first.");
    }

    for (new bay = 0; bay < sizeof ParkingBays; bay++)
    {
        if (!ParkingBayFree(bay, previous))
        {
            continue;
        }
        new car = CreateVehicle(CarModels[selection], ParkingBays[bay][0],
            ParkingBays[bay][1], ParkingBays[bay][2], 90.0, 1, 1, 180);
        if (car == INVALID_VEHICLE_ID)
        {
            return SendClientMessage(playerid, CITY_ERROR, "Could not spawn a car. Try again later.");
        }
        if (previous != 0)
        {
            DestroyVehicle(previous);
        }
        PlayerCar[playerid] = car;
        return SendClientMessage(playerid, CITY_ACCENT, "Garage | Your %s is parked outside.", CarNames[selection]);
    }
    return SendClientMessage(playerid, CITY_ERROR, "Every parking bay is occupied. Try again shortly.");
}

stock ReturnCar(playerid)
{
    new car = PlayerCar[playerid];
    if (car == 0)
    {
        return SendClientMessage(playerid, CITY_ERROR, "You have no active car.");
    }
    if (VehicleOccupied(car))
    {
        return SendClientMessage(playerid, CITY_ERROR, "Your car must be empty before you return it.");
    }
    if (!IsPlayerInRangeOfPoint(playerid, 35.0, GARAGE_X, GARAGE_Y, GARAGE_Z))
    {
        return SendClientMessage(playerid, CITY_ERROR, "Visit the garage to return your car.");
    }
    DestroyVehicle(car);
    PlayerCar[playerid] = 0;
    return SendClientMessage(playerid, CITY_ACCENT, "Garage | Car returned.");
}

stock LocateCar(playerid)
{
    new car = PlayerCar[playerid];
    if (car == 0)
    {
        return SendClientMessage(playerid, CITY_ERROR, "You have no active car.");
    }
    new Float:x, Float:y, Float:z;
    GetVehiclePos(car, x, y, z);
    SetWaypoint(playerid, x, y, z);
    return SendClientMessage(playerid, CITY_ACCENT, "GPS | Waypoint set to your car's current location.");
}

stock SetWaypoint(playerid, Float:x, Float:y, Float:z)
{
    HasWaypoint[playerid] = true;
    SetPlayerCheckpoint(playerid, x, y, z, 4.0);
}

public OnPlayerEnterCheckpoint(playerid)
{
    if (HasWaypoint[playerid])
    {
        HasWaypoint[playerid] = false;
        DisablePlayerCheckpoint(playerid);
        SendClientMessage(playerid, CITY_ACCENT, "GPS | You reached your destination.");
    }
    return 1;
}

stock SetRecipient(playerid, const input[])
{
    new length = strlen(input);
    if (length == 0 || length > 4)
    {
        return SendClientMessage(playerid, CITY_ERROR, "Enter a valid online player ID.");
    }
    for (new index = 0; index < length; index++)
    {
        if (input[index] < '0' || input[index] > '9')
        {
            return SendClientMessage(playerid, CITY_ERROR, "Enter a valid online player ID.");
        }
    }
    new recipient = strval(input);
    if (recipient >= MAX_PLAYERS || recipient == playerid || !IsPlayerConnected(recipient))
    {
        return SendClientMessage(playerid, CITY_ERROR, "Choose another player who is online.");
    }
    MessageRecipient[playerid] = recipient;
    RecipientSession[playerid] = SessionID[recipient];
    return ShowPlayerDialog(playerid, DIALOG_SMS_BODY, DIALOG_STYLE_INPUT,
        "{FFAE60}New message", "Write a message up to 80 characters.", "Send", "Cancel");
}

stock SendTextMessage(playerid, input[])
{
    new recipient = MessageRecipient[playerid];
    MessageRecipient[playerid] = INVALID_PLAYER_ID;
    if (recipient == INVALID_PLAYER_ID || !IsPlayerConnected(recipient) ||
        RecipientSession[playerid] != SessionID[recipient])
    {
        return SendClientMessage(playerid, CITY_ERROR, "That player is no longer available.");
    }
    new length = strlen(input);
    if (length == 0 || length > 80)
    {
        return SendClientMessage(playerid, CITY_ERROR, "Use between 1 and 80 characters.");
    }
    new now = GetTickCount();
    if (HasSentMessage[playerid] && now - LastMessageAt[playerid] < 2000)
    {
        return SendClientMessage(playerid, CITY_ERROR, "Wait a moment before sending another text.");
    }

    for (new index = 0; index < length; index++)
    {
        if (input[index] == '{') input[index] = '(';
        if (input[index] == '}') input[index] = ')';
        if (input[index] < ' ') input[index] = ' ';
    }

    new senderName[MAX_PLAYER_NAME + 1];
    GetPlayerName(playerid, senderName, sizeof senderName);
    SendClientMessage(recipient, CITY_TEXT, "SMS from %s (ID %d): %s", senderName, playerid, input);
    LastMessageAt[playerid] = now;
    HasSentMessage[playerid] = true;
    return SendClientMessage(playerid, CITY_ACCENT, "Phone | Message sent.");
}
