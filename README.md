# Fan Curve

Runs a Mac's fans from a curve you can edit. Supports M1-family Macs with fans.

- The fans follow the hottest CPU or GPU sensor.
- Laptops have one curve for the power adapter and one for the battery.
- The **Cooler** to **Quieter** slider moves the whole curve and keeps its shape.
- Drag a point to reshape the curve, or click the line to add one. A curve has 2 to 10 points. With the chart in focus, Space selects the next point, the arrow keys move it and Delete removes it.
- Every edit can be undone. **Reset** restores the standard curve.
- **Turn Off** hands the fans back to macOS at any time.
- If the sensors stop answering for 20 seconds, or a fan cannot be set, the fans go back to macOS.
- While the curve is on, the fans never stop: 0% is the fan's minimum speed.

## How the fans stay steady

Cores jump several degrees between readings, so a curve on its own makes the fans surge up and down.

- The curve follows a 25-second average of the hottest sensor.
- The fans speed up once that average climbs 2 °C.
- They slow down only when the last five minutes stayed at least 4 °C below the temperature they are set for, so work that comes and goes gets one steady speed.
- At 95 °C for six seconds they go straight to full speed whatever the curve says.

## Standard curves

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

Choose **Turn On**, then allow Fan Curve in System Settings > General > Login Items & Extensions.

To uninstall, choose **Turn Off**, wait for the fans to return to macOS, then delete the app.

After installing a new build, restart the helper:

```bash
sudo launchctl kickstart -k system/com.ghentilabs.fancurve.helper
```

## Test

```bash
swift test
```
