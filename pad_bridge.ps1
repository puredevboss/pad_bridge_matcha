$Name = "pad_bridge for Matcha"
$Author = "puredevboss"
$Host.UI.RawUI.WindowTitle = "$Name - by $Author"
Write-Host "$Name - made by $Author"
Write-Host "github.com/puredevboss/pad_bridge_matcha"
Write-Host "Open source (MIT). Credit $Author if you use or share it."
Write-Host ""

try {
if (-not ("PadBridge3" -as [type])) {
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Threading;
using Microsoft.Win32.SafeHandles;

public static class PadBridge3
{
    [StructLayout(LayoutKind.Sequential)]
    struct GAMEPAD { public ushort Buttons; public byte LT; public byte RT; public short LX, LY, RX, RY; }
    [StructLayout(LayoutKind.Sequential)]
    struct STATE { public uint Packet; public GAMEPAD Pad; }

    [DllImport("xinput1_4.dll", EntryPoint = "XInputGetState")] static extern uint Get14(uint i, out STATE s);
    [DllImport("xinput1_3.dll", EntryPoint = "XInputGetState")] static extern uint Get13(uint i, out STATE s);
    [DllImport("xinput9_1_0.dll", EntryPoint = "XInputGetState")] static extern uint Get910(uint i, out STATE s);
    [DllImport("user32.dll")] static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
    [DllImport("winmm.dll")] static extern uint timeBeginPeriod(uint ms);
    [DllImport("winmm.dll")] static extern uint timeEndPeriod(uint ms);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr w, out uint pid);
    [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint access, bool inherit, uint pid);
    [DllImport("kernel32.dll")] static extern IntPtr GetCurrentProcess();
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
    [DllImport("advapi32.dll")] static extern bool OpenProcessToken(IntPtr p, uint access, out IntPtr token);
    [DllImport("advapi32.dll")] static extern bool GetTokenInformation(IntPtr token, int cls, out int info, int len, out int ret);
    delegate bool CtrlHandler(uint type);
    [DllImport("kernel32.dll")] static extern bool SetConsoleCtrlHandler(CtrlHandler h, bool add);

    [StructLayout(LayoutKind.Sequential)]
    struct SP_DEVICE_INTERFACE_DATA { public uint cbSize; public Guid InterfaceClassGuid; public uint Flags; public IntPtr Reserved; }
    [StructLayout(LayoutKind.Sequential)]
    struct HIDD_ATTRIBUTES { public uint Size; public ushort VendorID; public ushort ProductID; public ushort VersionNumber; }
    [StructLayout(LayoutKind.Sequential)]
    struct HIDP_CAPS
    {
        public ushort Usage; public ushort UsagePage; public ushort InputReportByteLength;
        public ushort OutputReportByteLength; public ushort FeatureReportByteLength;
        [MarshalAs(UnmanagedType.ByValArray, SizeConst = 27)] public ushort[] Rest;
    }

    [DllImport("hid.dll")] static extern void HidD_GetHidGuid(out Guid g);
    [DllImport("hid.dll")] static extern bool HidD_GetAttributes(SafeFileHandle h, ref HIDD_ATTRIBUTES a);
    [DllImport("hid.dll")] static extern bool HidD_GetPreparsedData(SafeFileHandle h, out IntPtr data);
    [DllImport("hid.dll")] static extern bool HidD_FreePreparsedData(IntPtr data);
    [DllImport("hid.dll")] static extern int HidP_GetCaps(IntPtr data, out HIDP_CAPS caps);
    [DllImport("setupapi.dll", CharSet = CharSet.Unicode)]
    static extern IntPtr SetupDiGetClassDevs(ref Guid g, IntPtr enumerator, IntPtr parent, uint flags);
    [DllImport("setupapi.dll", SetLastError = true)]
    static extern bool SetupDiEnumDeviceInterfaces(IntPtr set, IntPtr info, ref Guid g, uint index, ref SP_DEVICE_INTERFACE_DATA d);
    [DllImport("setupapi.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern bool SetupDiGetDeviceInterfaceDetail(IntPtr set, ref SP_DEVICE_INTERFACE_DATA d, IntPtr detail, uint size, out uint required, IntPtr info);
    [DllImport("setupapi.dll")] static extern bool SetupDiDestroyDeviceInfoList(IntPtr set);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern SafeFileHandle CreateFile(string path, uint access, uint share, IntPtr sec, uint disposition, uint flags, IntPtr template);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool ReadFile(SafeFileHandle h, byte[] buf, uint len, out uint read, IntPtr overlapped);

    const byte TRIGGER = 30;
    static readonly byte[] Keys = { 0x7C, 0x7D, 0x7E, 0x7F };
    static readonly bool[] Held = new bool[4];
    static volatile bool stop;
    static int api = -1;
    static CtrlHandler handler;

    static volatile bool psOn;
    static volatile int psLT, psRT, psLB, psRB;

    static uint GetState(uint i, out STATE s)
    {
        s = new STATE();
        if (api == -1)
        {
            try { Get14(0, out s); api = 0; }
            catch (DllNotFoundException)
            {
                try { Get13(0, out s); api = 1; }
                catch (DllNotFoundException) { Get910(0, out s); api = 2; }
            }
        }
        if (api == 0) return Get14(i, out s);
        if (api == 1) return Get13(i, out s);
        return Get910(i, out s);
    }

    static int Kind(ushort vid, ushort pid)
    {
        if (vid != 0x054C) return 0;
        if (pid == 0x05C4 || pid == 0x09CC || pid == 0x0BA0) return 1;
        if (pid == 0x0CE6 || pid == 0x0DF2) return 2;
        return 0;
    }

    static SafeFileHandle FindSony(out int kind, out int reportLen)
    {
        kind = 0; reportLen = 0;
        Guid g; HidD_GetHidGuid(out g);
        IntPtr set = SetupDiGetClassDevs(ref g, IntPtr.Zero, IntPtr.Zero, 0x12);
        if (set == IntPtr.Zero || set == new IntPtr(-1)) return null;
        try
        {
            for (uint i = 0; ; i++)
            {
                SP_DEVICE_INTERFACE_DATA d = new SP_DEVICE_INTERFACE_DATA();
                d.cbSize = (uint)Marshal.SizeOf(typeof(SP_DEVICE_INTERFACE_DATA));
                if (!SetupDiEnumDeviceInterfaces(set, IntPtr.Zero, ref g, i, ref d)) break;
                uint need;
                SetupDiGetDeviceInterfaceDetail(set, ref d, IntPtr.Zero, 0, out need, IntPtr.Zero);
                if (need == 0) continue;
                IntPtr detail = Marshal.AllocHGlobal((int)need);
                string path = null;
                try
                {
                    Marshal.WriteInt32(detail, IntPtr.Size == 8 ? 8 : 6);
                    if (SetupDiGetDeviceInterfaceDetail(set, ref d, detail, need, out need, IntPtr.Zero))
                        path = Marshal.PtrToStringUni(IntPtr.Add(detail, 4));
                }
                finally { Marshal.FreeHGlobal(detail); }
                if (path == null) continue;

                SafeFileHandle h = CreateFile(path, 0xC0000000, 3, IntPtr.Zero, 3, 0, IntPtr.Zero);
                if (h.IsInvalid) { h.Dispose(); h = CreateFile(path, 0x80000000, 3, IntPtr.Zero, 3, 0, IntPtr.Zero); }
                if (h.IsInvalid) { h.Dispose(); continue; }
                HIDD_ATTRIBUTES a = new HIDD_ATTRIBUTES();
                a.Size = (uint)Marshal.SizeOf(typeof(HIDD_ATTRIBUTES));
                int k = HidD_GetAttributes(h, ref a) ? Kind(a.VendorID, a.ProductID) : 0;
                if (k == 0) { h.Dispose(); continue; }
                IntPtr pre;
                if (!HidD_GetPreparsedData(h, out pre)) { h.Dispose(); continue; }
                HIDP_CAPS caps;
                HidP_GetCaps(pre, out caps);
                HidD_FreePreparsedData(pre);
                if (caps.UsagePage != 1 || caps.Usage != 5 || caps.InputReportByteLength < 10) { h.Dispose(); continue; }
                kind = k; reportLen = caps.InputReportByteLength;
                return h;
            }
        }
        finally { SetupDiDestroyDeviceInfoList(set); }
        return null;
    }

    static void SonyLoop()
    {
        while (!stop)
        {
            int kind, len;
            SafeFileHandle h = null;
            try { h = FindSony(out kind, out len); } catch { kind = 0; len = 0; }
            if (h == null) { Thread.Sleep(1000); continue; }
            Console.WriteLine((kind == 1 ? "DualShock 4" : "DualSense") + " connected (USB).");
            byte[] buf = new byte[len];
            uint read;
            using (h)
            {
                while (!stop && ReadFile(h, buf, (uint)len, out read, IntPtr.Zero))
                {
                    if (read < 10 || buf[0] != 0x01) continue;
                    if (kind == 1)
                    {
                        psLT = buf[8]; psRT = buf[9];
                        psLB = buf[6] & 1; psRB = buf[6] & 2;
                    }
                    else
                    {
                        psLT = buf[5]; psRT = buf[6];
                        psLB = buf[9] & 1; psRB = buf[9] & 2;
                    }
                    psOn = true;
                }
            }
            psOn = false; psLT = 0; psRT = 0; psLB = 0; psRB = 0;
            if (!stop) Console.WriteLine((kind == 1 ? "DualShock 4" : "DualSense") + " disconnected.");
            Thread.Sleep(500);
        }
    }

    static readonly string[] Names = { "LT/L2 -> F13", "RT/R2 -> F14", "LB/L1 -> F15", "RB/R1 -> F16" };
    static bool warned;

    static int Elevated(IntPtr proc)
    {
        IntPtr tok;
        if (!OpenProcessToken(proc, 8, out tok)) return -1;
        int e, ret;
        bool ok = GetTokenInformation(tok, 20, out e, 4, out ret);
        CloseHandle(tok);
        return ok ? (e != 0 ? 1 : 0) : -1;
    }

    static void CheckTarget()
    {
        if (warned || Elevated(GetCurrentProcess()) == 1) return;
        uint pid;
        GetWindowThreadProcessId(GetForegroundWindow(), out pid);
        IntPtr p = OpenProcess(0x1000, false, pid);
        if (p == IntPtr.Zero) return;
        int e = Elevated(p);
        CloseHandle(p);
        if (e != 0) {
            warned = true;
            Console.WriteLine("");
            Console.WriteLine("WARNING: the game looks like it is running as administrator, and Windows may be blocking these key presses.");
            Console.WriteLine("If your aim key does not react, close this window and run pad_bridge from PowerShell opened with 'Run as administrator'.");
            Console.WriteLine("");
        }
    }

    static void Key(int i, bool down)
    {
        keybd_event(Keys[i], 0, down ? 0u : 2u, UIntPtr.Zero);
        Held[i] = down;
        Console.WriteLine("  " + Names[i] + (down ? " on" : " off"));
        if (down) CheckTarget();
    }

    static void ReleaseAll()
    {
        for (int i = 0; i < 4; i++) if (Held[i]) Key(i, false);
    }

    public static void Run()
    {
        handler = type => { stop = true; ReleaseAll(); return type == 0 || type == 1; };
        SetConsoleCtrlHandler(handler, true);
        timeBeginPeriod(1);
        Console.WriteLine("Running. LT/L2=F13  RT/R2=F14  LB/L1=F15  RB/R1=F16.  Close this window or press Ctrl+C to stop.");
        Console.WriteLine("Works with Xbox controllers, and DualShock 4 / DualSense over USB.");
        Thread sony = new Thread(SonyLoop);
        sony.IsBackground = true;
        sony.Start();

        uint pad = 0;
        bool xOn = false;
        DateTime lastScan = DateTime.MinValue;
        STATE s = new STATE();
        try
        {
            while (!stop)
            {
                bool xNow = false;
                if (xOn || (DateTime.UtcNow - lastScan).TotalSeconds > 1)
                {
                    if (GetState(pad, out s) == 0) xNow = true;
                    else
                    {
                        lastScan = DateTime.UtcNow;
                        for (uint p = 0; p < 4 && !xNow; p++) if (GetState(p, out s) == 0) { pad = p; xNow = true; }
                    }
                }
                if (xNow != xOn)
                {
                    xOn = xNow;
                    Console.WriteLine(xOn ? "Xbox controller " + (pad + 1) + " connected." : "Xbox controller disconnected.");
                }
                bool ps = psOn;
                bool[] now = {
                    (xOn && s.Pad.LT > TRIGGER) || (ps && psLT > TRIGGER),
                    (xOn && s.Pad.RT > TRIGGER) || (ps && psRT > TRIGGER),
                    (xOn && (s.Pad.Buttons & 0x0100) != 0) || (ps && psLB != 0),
                    (xOn && (s.Pad.Buttons & 0x0200) != 0) || (ps && psRB != 0)
                };
                for (int i = 0; i < 4; i++) if (now[i] != Held[i]) Key(i, now[i]);
                Thread.Sleep(xOn || ps ? 4 : 50);
            }
        }
        finally
        {
            ReleaseAll();
            timeEndPeriod(1);
            Console.WriteLine("Stopped.");
        }
    }
}
'@
}
    [PadBridge3]::Run()
} catch {
    Write-Host ""
    Write-Host "pad_bridge stopped with an error: $($_.Exception.Message)" -ForegroundColor Red
    Read-Host "Press Enter to close"
}
