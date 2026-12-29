# FunkeyAndroid (beta)

U.B. Funkeys on an Android phone, offline: the game runs in [Ruffle](https://ruffle.rs), and the launcher and
local server of [FunkeyReborn](https://github.com/FunkeyReborn/FunkeyReborn) run inside the app
([Pyodide](https://pyodide.org)). No PC and no network are needed to play.

**The source code in this repository contains no game files.** You build your own APK from your own copy of
the game, on your PC. That APK is for your own use: **do not share it**.

## Make your APK

You need Python 3.10 or newer, and the Windows zip of your game made with FunkeyReborn
(`FunkeyReborn-*-core-normal-mods-windows*.zip`, the version without HD).

1. Download `FunkeyAndroid.zip` from the [download page](https://funkeyreborn.github.io/Distribution/#android) and unpack it.
2. Put your game zip in that folder, or in the folder above it.
3. Run `Build_APK.bat` (or `py make_apk.py <your game zip>`; on macOS and Linux `python3 make_apk.py`).
4. Copy `FunkeyReborn.apk` to the phone (Android 7 or newer) and open it.

The first run makes `key.json`, your signing key. Keep it: Android only installs an update over the app if
it is signed with the same key. Do not share it either.

## In the app

The ☰ button opens the phone menu: Funkeys, worlds, coins, chest, shops, houses, day and night, weather,
seasons, the level editors of Ace and Mulch, Angus' Lab and the settings. A long press is a right click.

The menu speaks the language of the game (English, French, Spanish). Settings, "My save": export your save
(share it to another app, or save it on the phone) and import it on another phone. The file holds your account:
only send it to people you trust.

Arrow buttons show up by themselves in the mini games (Settings: automatic, always or never).

## Beta: what to expect

- Not available on the phone: iFunk, joining other players, the admin panel.
- Some sounds may keep playing: Settings, "Couper les sons coincés".
- The level editors take a while to load. They have been tested in a desktop browser with touch input,
  not on every phone.
- A black screen has been reported and is not explained yet. When you report a bug, say what you were
  doing and copy the log (Settings, Journal). Check it for personal data before posting it.

## Build the app itself

Only needed to change the app. Clone FunkeyReborn next to this repository, install a JDK and the Android
build tools (on Debian and Ubuntu: `default-jdk android-sdk-build-tools dalvik-exchange
android-sdk-platform-23 aapt zipalign`), then:

    python3 build.py

It writes `out/base.apk` and `out/FunkeyAndroid.zip` (the release file). Ruffle 0.8.0 and Pyodide 314.0.8
are downloaded on the first run.

## Credits

MIT. FunkeyReborn is derived from [OpenFK](https://github.com/GittyMac/OpenFK) by Lako and GittyMac.
Ruffle (MIT / Apache 2.0) and Pyodide (MPL 2.0) are included in the built app. U.B. Funkeys belongs to Mattel;
this project is not affiliated with Mattel.
