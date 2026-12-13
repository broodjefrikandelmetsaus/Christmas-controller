# Christmas Premium

Native Flutter Android app for controlling a fixed set of eight Philips Hue lights.

## Design direction

A restrained Nothing OS-inspired visual direction: near-black surfaces, white typography, small red accents, mono-spaced technical labels and a clean, functional layout. No gradients or AI-style decoration.

## Features

- Philips Hue Bridge connection over the local network.
- Pairing support when the Hue Bridge link button has been pressed.
- Eight explicitly selected Hue lights; smart plugs and all other lights are excluded.
- Custom Christmas light animation with normal group cycling and independent randomized Mix mode.
- Speed control from 0.5x to 2.5x.
- Android foreground service so the animation can continue when the app is swiped from Recents.
- STOP restores only the eight participating lights to warm gold/cream at approximately 55% brightness.
- Separate recall button for a locally available Hue scene named Ontspannen.

Android can still stop a foreground service after a force-stop, some system/firmware restrictions or a device restart. This is not a guarantee of uninterrupted operation in every Android state.

## Build

GitHub Actions generates the Android platform project, installs the native foreground-service bridge, analyzes the Dart code and builds a release APK on every push to main.

Open Actions, then Android APK, choose the latest successful run, and download the Christmas-Premium-Android artifact.

To build locally, install the Flutter stable SDK and run tool/bootstrap_android.sh, flutter pub get, flutter analyze and flutter build apk --release.

## Hue configuration

Default Bridge address: 192.168.178.59.

You can enter an existing Hue API username or pair through the app. Pairing requires pressing the physical link button on the Bridge when prompted.

The app only addresses Hue light IDs 2, 7, 16, 18, 21, 27, 28 and 29. STOP writes restoration values only to those IDs. It does not write to smart plugs or other lights.

## Source recovery note

The uploaded APK is a compiled Flutter release and does not contain its original Dart source project. This repository reconstructs the native Flutter project and app behavior from the compiled APK's recoverable metadata and the project's recorded requirements; it is not a byte-for-byte recovery of the original source.
