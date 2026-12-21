# Fan Curve

Runs a Mac's fans from a curve you can edit. Supports M1-family Macs with fans.

- The fans follow the hottest CPU or GPU sensor.
- Laptops have one curve for the power adapter and one for the battery.
- A curve has 2 to 10 points. Drag them, or add and remove them with the buttons below the chart.
- **macOS** hands the fans back to macOS at any time. **Reset Curve** restores the standard curve.
- The curve follows a 40-second average of that sensor, and the fans hold their speed until the curve asks for one at least 6 points away, so they settle instead of chasing every spike.
- At 95 °C for six seconds the fans run at full speed whatever the curve says.
- If the sensors stop answering or a fan cannot be set, the fans go back to macOS.
- While the curve is on, the fans never stop: 0% is the fan's minimum speed.

The standard curves stay quiet at everyday temperatures. On the power adapter:

| Temperature | 50 °C | 65 °C | 75 °C | 82 °C | 88 °C |
|---|---|---|---|---|---|
| Fan speed | 0% | 15% | 45% | 75% | 100% |

On the battery:

| Temperature | 55 °C | 70 °C | 80 °C | 86 °C | 92 °C |
|---|---|---|---|---|---|
| Fan speed | 0% | 15% | 45% | 75% | 100% |

A background helper runs the curve as root, so it keeps working when the app is closed.

## Install

Set any other fan control app to automatic and quit it first.

`build.sh` signs with the GhentiLabs Developer ID. To build with your own, change the identity there and the team ID in `Sources/FanCurveHelper/main.swift`.

```bash
./build.sh
ditto "build/Fan Curve.app" "/Applications/Fan Curve.app"
open "/Applications/Fan Curve.app"
```

Choose **My Curve**, then allow Fan Curve in System Settings > General > Login Items & Extensions.

To uninstall, choose **macOS**, wait for the fans to return to macOS, then delete the app.

After installing a new build, restart the helper:

```bash
sudo launchctl kickstart -k system/com.ghentilabs.fancurve.helper
```

## Test

```bash
swift test
```
