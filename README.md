# Athlon City Launcher

An Android launcher built with Flutter, with a standalone open.mp playtest for the Athlon City garage and phone.

## Install the Android test build

1. Open the repository's **Actions** tab and select **Android APK**. Open a green run or choose **Run workflow** to start one.
2. Download **athlon-city-debug-apk** from the run's artifacts. Extract the ZIP and install `app-debug.apk` on a physical Android phone.
3. Open **Server settings** in the launcher. Enter your server's hostname or IPv4 address and UDP port, usually `7777`. Open the same address directly in your multiplayer client to verify that it can connect.
4. If your client documents an Android link with the form `scheme://host:port`, enter its scheme in **Client link scheme**. In other cases, use **Join server** to copy the address and add it in the game client. Revisit this setting if you change clients.

The launcher checks the standard SA-MP UDP info query to show the server name and player count. A server can accept players with status queries disabled. **No response** also appears if the phone cannot reach the server's UDP port.

This is a debug build for testing. GitHub's standard hosted runners use your account's Actions allowance. Keep a dedicated signing key for release builds. When installing a newer debug build signed with a different key, Android requires uninstalling the old app first, which clears its settings.

[Flutter Android build documentation](https://docs.flutter.dev/deployment/android) · [GitHub Actions artifacts](https://docs.github.com/en/actions/tutorials/store-and-share-data)

## Work on a 4 GB, sixth-generation i3 laptop

Edit `launcher/lib/` and the Pawn source in a lightweight editor such as VS Code. Use GitHub Actions to build the APK and install the artifact on your phone. Run the game server on a Linux VPS when you want players outside your local network to join. Google lists 8 GB RAM as the minimum for Android Studio alone on Windows and Linux. The emulator needs more. A local command-line build can still take significant memory and time on this laptop.

For local builds on a machine with the Android SDK, use Flutter **3.44.4**, JDK **17** or compatible, Android SDK platforms **35** and **36**, build tools **35.0.0** and **36.0.0**, Android NDK **28.2.13676358**, and CMake **3.22.1**.

```sh
cd launcher
flutter pub get --enforce-lockfile
flutter analyze
flutter test
flutter build apk --debug
```

The APK is at `launcher/build/app/outputs/flutter-apk/app-debug.apk` relative to the repository root. You can bake in your server address with `--dart-define=SERVER_HOST=play.example.com --dart-define=SERVER_PORT=7777`. The app can still change it through **Server settings**.

[Android Studio system requirements](https://developer.android.com/studio/install) · [Flutter Android setup](https://docs.flutter.dev/platform-integration/android/setup)

## Build Athlon City with the SMRP client

The optional ARM64 game module uses the multiplayer source from the [SMRP Android project](https://github.com/Stephen-Joseph/smrp-samp-mobile), tested for integration against commit `9b99fef7ea41ec81f2280f4c1fbb2e06ff6a0714`. Athlon City's Flutter launcher opens the game activity in the same APK. The game reads the server, port, and nickname from `SAMP/settings.ini` in its private cache directory.

Use a checkout of your SMRP client and a local runtime directory that you have permission to package in your build. Put the authorized APK assets under `assets/`, including the runtime's `assetfile.txt`, and the matching ARM64 runtime libraries under `jniLibs/arm64-v8a/`. Keep the runtime directory outside Git. The game-cache ZIP is a separate file selected on the phone after install.

From the `launcher` folder on Linux or macOS:

```sh
export ORG_GRADLE_PROJECT_smrpClientDir=/absolute/path/to/smrp-samp-mobile
export ORG_GRADLE_PROJECT_smrpRuntimeDir=/absolute/path/to/authorized-runtime
flutter build apk --debug --split-per-abi --target-platform android-arm64
```

On Windows PowerShell, use `$env:ORG_GRADLE_PROJECT_smrpClientDir = 'C:\path\to\smrp-samp-mobile'` and the equivalent `$env:ORG_GRADLE_PROJECT_smrpRuntimeDir` setting before running Flutter. The APK is at `build/app/outputs/flutter-apk/app-arm64-v8a-debug.apk` relative to the launcher folder.

Install the APK on an ARM64 Android phone. Add your server in **Server settings**, tap **Join server**, and select the SMRP game-cache ZIP when prompted. The ZIP can have the game folders directly at its root or under a single `files/` directory. When the files finish importing, enter your nickname and tap **Play**.

To compile the SMRP client and verify the integration without bundling the game runtime, leave `smrpRuntimeDir` unset. The **Android APK** workflow can also build this development package when run manually with **Build the ARM64 development APK with the SMRP client** enabled. That package verifies the build and shows the runtime requirement on **Join server**.

## Run the standalone open.mp playtest

1. Extract an [open.mp server release](https://github.com/openmultiplayer/open.mp/releases) for your host. The demo targets open.mp **1.6.7.3218** and uses the open.mp Pawn include bundled in that release.
2. Copy `server/gamemodes/athlon_demo.pwn` into the release's `gamemodes/` folder. On Windows, open the file with the bundled Qawno editor and compile it. On Linux, run the commands below from the extracted open.mp server root after installing the release's required 32-bit runtime libraries.
3. In this fresh open.mp installation, copy `server/config.example.json` to `config.json` in the server root. Run `omp-server.exe` on Windows or `./omp-server` on Linux.
4. Connect and spawn. Use `/garage` to take out one of three stock cars, locate it, or return it. Use `/phone` to get a garage waypoint or send a text to another online player. The recipient can find their current player ID under **My number**.

```sh
LD_LIBRARY_PATH="$PWD/qawno" ./qawno/pawncc gamemodes/athlon_demo.pwn \
  -i"$PWD/qawno/include" -o"$PWD/gamemodes/athlon_demo.amx"
```

Use the laptop's LAN address on a phone connected to the same Wi-Fi. On a VPS, allow inbound UDP on the configured game port. The demo uses temporary session IDs and vehicles. For the existing Athlon City gamemode, merge the commands and handlers into its existing router and persistence layer when you're ready to integrate them.

## Add custom vehicles and a realistic phone

**First, test the client.** Flutter builds the launcher that runs before the game. The mobile multiplayer client renders the game and its overlays. Pick an authorized Android client and confirm it can connect to your open.mp server. Test its documented join link, dialog input, vehicle support, and any overlay or asset API on a physical phone. The Windows CEF and Mod Loader integrations from the notes require separate PC clients.

**Vehicles.** Keep one server-side vehicle catalog for the dealership, ownership, and upgrades. `CreateVehicle` spawns a GTA vehicle model. The open.mp artwork functions cover custom objects and skins. For a custom-looking drivable car, start by replacing one stock model through each supported client's asset loader using an original or licensed model and textures. Ship the same model mapping and asset version to every supported client. A client without that asset renders the stock model. A consistent replacement can be verified with two players before expanding the catalog. If your Android client provides no asset loader, mobile players will see the stock cars.

**Asset updates.** Once the client can import assets, publish a versioned HTTPS manifest with each asset's path, size, and SHA-256 checksum. Have the launcher verify downloads before handing them off through the client's supported import API. Use an app-owned staging directory and apply a pack only after every file passes verification.

**In-game phone.** The playtest uses standard GTA dialogs for messaging and GPS. For a full-screen phone with touch targets, animations, and notifications, build a separate overlay for each supported client. You can use a CEF bridge on a supported Windows client. Android needs an overlay interface supplied by your chosen mobile client. Keep messages, account identities, banking, and vehicle ownership authoritative on the server, and store them persistently when moving beyond the playtest.

[open.mp vehicle creation](https://open.mp/docs/scripting/functions/CreateVehicle) · [Custom object models](https://open.mp/docs/scripting/functions/AddSimpleModel) · [Custom skins](https://open.mp/docs/scripting/functions/AddCharModel) · [open.mp's Android statement](https://open.mp/blog/samp-mobile)
