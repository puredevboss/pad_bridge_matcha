import ctypes
import time
from ctypes import wintypes

NAME = "pad_bridge for Matcha"
AUTHOR = "puredevboss"
CREDITS = (
    NAME + " - made by " + AUTHOR,
    "github.com/puredevboss/pad_bridge_matcha",
    "Open source (MIT). Credit " + AUTHOR + " if you use or share it.",
)

class XINPUT_GAMEPAD(ctypes.Structure):
    _fields_ = [("wButtons", wintypes.WORD), ("bLeftTrigger", ctypes.c_ubyte),
                ("bRightTrigger", ctypes.c_ubyte), ("sThumbLX", ctypes.c_short),
                ("sThumbLY", ctypes.c_short), ("sThumbRX", ctypes.c_short),
                ("sThumbRY", ctypes.c_short)]

class XINPUT_STATE(ctypes.Structure):
    _fields_ = [("dwPacketNumber", wintypes.DWORD), ("Gamepad", XINPUT_GAMEPAD)]

xinput = None
for name in ("xinput1_4", "xinput1_3", "xinput9_1_0"):
    try:
        xinput = ctypes.WinDLL(name)
        break
    except OSError:
        pass
if xinput is None:
    raise SystemExit("XInput not found on this PC.")
XInputGetState = xinput.XInputGetState
XInputGetState.argtypes = [wintypes.DWORD, ctypes.POINTER(XINPUT_STATE)]
XInputGetState.restype = wintypes.DWORD

ULONG_PTR = ctypes.c_size_t

class KEYBDINPUT(ctypes.Structure):
    _fields_ = [("wVk", wintypes.WORD), ("wScan", wintypes.WORD), ("dwFlags", wintypes.DWORD),
                ("time", wintypes.DWORD), ("dwExtraInfo", ULONG_PTR)]

class MOUSEINPUT(ctypes.Structure):
    _fields_ = [("dx", wintypes.LONG), ("dy", wintypes.LONG), ("mouseData", wintypes.DWORD),
                ("dwFlags", wintypes.DWORD), ("time", wintypes.DWORD), ("dwExtraInfo", ULONG_PTR)]

class _U(ctypes.Union):
    _fields_ = [("ki", KEYBDINPUT), ("mi", MOUSEINPUT)]

class INPUT(ctypes.Structure):
    _fields_ = [("type", wintypes.DWORD), ("u", _U)]

user32 = ctypes.WinDLL("user32", use_last_error=True)
SendInput = user32.SendInput
SendInput.argtypes = [wintypes.UINT, ctypes.POINTER(INPUT), ctypes.c_int]
KEYUP = 0x0002

def key(vk, down):
    inp = INPUT(type=1)
    inp.u.ki = KEYBDINPUT(wVk=vk, wScan=0, dwFlags=0 if down else KEYUP, time=0, dwExtraInfo=0)
    SendInput(1, ctypes.byref(inp), ctypes.sizeof(INPUT))

TRIGGER = 30
MAP = [
    ("Left trigger",  0x7C, lambda g: g.bLeftTrigger > TRIGGER),
    ("Right trigger", 0x7D, lambda g: g.bRightTrigger > TRIGGER),
    ("LB",            0x7E, lambda g: bool(g.wButtons & 0x0100)),
    ("RB",            0x7F, lambda g: bool(g.wButtons & 0x0200)),
]

def main():
    winmm = ctypes.WinDLL("winmm")
    winmm.timeBeginPeriod(1)
    held = [False] * len(MAP)
    state = XINPUT_STATE()
    pad, connected, lastScan = 0, False, 0.0
    ctypes.windll.kernel32.SetConsoleTitleW(NAME + " - by " + AUTHOR)
    for line in CREDITS:
        print(line)
    print()
    print("Running. LT=F13  RT=F14  LB=F15  RB=F16.  Ctrl+C to stop.")
    try:
        while True:
            now = time.perf_counter()
            ok = XInputGetState(pad, ctypes.byref(state)) == 0
            if not ok:

                if connected:
                    print("Controller disconnected.")
                    connected = False
                for i, h in enumerate(held):
                    if h:
                        key(MAP[i][1], False)
                        held[i] = False
                if now - lastScan > 1.0:
                    lastScan = now
                    for p in range(4):
                        if XInputGetState(p, ctypes.byref(state)) == 0:
                            pad = p
                            break
                time.sleep(0.05)
                continue
            if not connected:
                connected = True
                print("Controller %d connected." % (pad + 1))
            g = state.Gamepad
            for i, (_, vk, test) in enumerate(MAP):
                d = test(g)
                if d != held[i]:
                    key(vk, d)
                    held[i] = d
            time.sleep(0.004)
    except KeyboardInterrupt:
        pass
    finally:
        for i, h in enumerate(held):
            if h:
                key(MAP[i][1], False)
        winmm.timeEndPeriod(1)
        print("Stopped.")

if __name__ == "__main__":
    main()
