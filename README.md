# pad_bridge for Matcha

Matcha scripts can't see controller input. pad_bridge fixes that: while a trigger or bumper is held, it holds a spare key that Roblox and Windows ignore, and any Matcha script can read that key with `iskeypressed`.

Open source under the MIT license. Made by puredevboss.

## Run it

**Easiest, nothing to install:** download `pad_bridge.ps1`, right-click it and choose **Run with PowerShell**. It works on any Windows 10 or 11 PC, with Xbox controllers and with **DualShock 4 and DualSense over USB** (no DS4Windows needed).

**Or with Python 3:**

```powershell
python pad_bridge.py
```

The Python version reads Xbox controllers only (PlayStation controllers need DS4Windows with it). Leave the window open while you play. Close it or press Ctrl+C to stop. It only reads your controller and presses keys: no internet, no files.

If it shows your controller connected and the presses (`LT/L2 -> F13 on`) but the game doesn't react, your game is running as administrator: run pad_bridge from PowerShell opened with **Run as administrator**.

## Key map

| Controller | Key held | VK code |
|---|---|---|
| Left trigger / L2 | F13 | `0x7C` |
| Right trigger / R2 | F14 | `0x7D` |
| Left bumper / L1 | F15 | `0x7E` |
| Right bumper / R1 | F16 | `0x7F` |

A trigger counts as pressed past 30/255 (Windows' own threshold).

## Use it in your own script

Read the keys with `iskeypressed`:

```lua
local PAD = { LT = 0x7C, RT = 0x7D, LB = 0x7E, RB = 0x7F }

local function padDown(button)
    local ok, down = pcall(iskeypressed, PAD[button])
    return ok and down == true and isrbxactive()
end

-- hold to aim on the left trigger
game:GetService("RunService").RenderStepped:Connect(function()
    if padDown("LT") then
        -- your aim code
    end
end)
```

Toggle on each press:

```lua
local on, prev = false, false
game:GetService("RunService").RenderStepped:Connect(function()
    local down = padDown("RB")
    if down and not prev then on = not on end
    prev = down
end)
```

If your script has a key-bind box that reads `iskeypressed`, the user can simply pull the trigger while binding: it captures `0x7C`-`0x7F` like any other key.

## Credit

If you use it in your script or share a changed copy, keep the credit line: **pad_bridge for Matcha by puredevboss** (github.com/puredevboss/pad_bridge_matcha).

## License

MIT, see [LICENSE](LICENSE). Made by puredevboss.
