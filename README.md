# Fan Curve

Runs a Mac's fans from a curve you can edit. Supports M1-family Macs with fans.

- The fans follow the hottest of 14 CPU and GPU sensors.
- At 95 °C the fans run at full speed whatever the curve says.
- If the sensors stop answering or a fan cannot be set, the fans go back to macOS.
- While the curve is on, the fans never stop: 0% is the fan's minimum speed.

A background helper runs the curve as root, so it keeps working when the app is closed.

## Install

Set any other fan control app to automatic and quit it first.

```bash
./build.sh
ditto "build/Fan Curve.app" "/Applications/Fan Curve.app"
open "/Applications/Fan Curve.app"
```

Turn on **Use curve**, then allow Fan Curve in System Settings > General > Login Items & Extensions.

To uninstall, turn off **Use curve**, wait for the fans to return to macOS, then delete the app.

After installing a new build, restart the helper:

```bash
sudo launchctl kickstart -k system/com.ghentilabs.fancurve.helper
```

## Test

```bash
swift test
```
