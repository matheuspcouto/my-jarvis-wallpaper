using System;
using System.IO;
using System.IO.MemoryMappedFiles;
using System.Runtime.InteropServices;

// Adaptador nativo somente de leitura. Mantém os contratos Windows/RTSS fora do PowerShell.
public static class JarvisNativeTelemetry
{
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct DEVMODE
    {
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)]
        public string dmDeviceName;
        public short dmSpecVersion, dmDriverVersion, dmSize, dmDriverExtra;
        public int dmFields, dmPositionX, dmPositionY, dmDisplayOrientation, dmDisplayFixedOutput;
        public short dmColor, dmDuplex, dmYResolution, dmTTOption, dmCollate;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)]
        public string dmFormName;
        public short dmLogPixels;
        public int dmBitsPerPel, dmPelsWidth, dmPelsHeight, dmDisplayFlags, dmDisplayFrequency;
        public int dmICMMethod, dmICMIntent, dmMediaType, dmDitherType, dmReserved1, dmReserved2,
            dmPanningWidth, dmPanningHeight;
    }

    [DllImport("user32.dll", CharSet = CharSet.Unicode, EntryPoint = "EnumDisplaySettings")]
    private static extern bool EnumDisplaySettings(string deviceName, int modeNumber,
                                                   ref DEVMODE mode);

    [DllImport("user32.dll")]
    private static extern IntPtr GetForegroundWindow();

    [DllImport("user32.dll")]
    private static extern uint GetWindowThreadProcessId(IntPtr window, out uint processId);

    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    private static extern IntPtr OpenFileMapping(uint access, bool inheritHandle, string name);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern IntPtr MapViewOfFile(IntPtr mapping, uint access, uint offsetHigh,
                                               uint offsetLow, UIntPtr bytesToMap);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool UnmapViewOfFile(IntPtr address);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool CloseHandle(IntPtr handle);

    public static int[] GetDisplayMode(string deviceName)
    {
        var mode = new DEVMODE();
        mode.dmSize = (short)Marshal.SizeOf(typeof(DEVMODE));
        if (!EnumDisplaySettings(deviceName, -1, ref mode))
            return null;
        return new int[] { mode.dmPelsWidth, mode.dmPelsHeight, mode.dmDisplayFrequency };
    }

    public static double? GetAfterburnerCpuTemperature()
    {
        try
        {
            using (var memory = MemoryMappedFile.OpenExisting(
                       "MAHMSharedMemory",
                       MemoryMappedFileRights
                           .Read)) using (var view =
                                              memory.CreateViewAccessor(
                                                  0, 0,
                                                  MemoryMappedFileAccess
                                                      .Read)) return ReadCpuTemperature(view);
        }
        catch (FileNotFoundException)
        {
            return null;
        }
        catch (UnauthorizedAccessException)
        {
            return null;
        }
    }

    private static double? ReadCpuTemperature(MemoryMappedViewAccessor view)
    {
        // MAHM v2: cabeçalho de 32 bytes e cinco campos char[MAX_PATH] antes do valor.
        const uint Signature = 0x4D41484D;
        const uint CpuTemperatureId = 0x80;
        const uint SystemSource = 0xFFFFFFFF;
        const int HeaderMinimum = 32;
        const int EntryValue = 5 * 260;
        const int EntryGpu = EntryValue + 16;
        const int EntrySourceId = EntryGpu + 4;
        if (view.Capacity < HeaderMinimum || view.ReadUInt32(0) != Signature ||
            (view.ReadUInt32(4) >> 16) != 2)
            return null;

        long start = view.ReadUInt32(8);
        long count = view.ReadUInt32(12);
        long stride = view.ReadUInt32(16);
        uint sampledAt = view.ReadUInt32(20);
        long age = DateTimeOffset.UtcNow.ToUnixTimeSeconds() - sampledAt;
        if (age < -2 || age > 30 || start < HeaderMinimum || count > 4096 ||
            stride < EntrySourceId + 4 || start > view.Capacity ||
            count > (view.Capacity - start) / stride)
            return null;

        double? hottest = null;
        for (long i = 0; i < count; i++)
        {
            long entry = start + i * stride;
            if (view.ReadUInt32(entry + EntrySourceId) != CpuTemperatureId ||
                view.ReadUInt32(entry + EntryGpu) != SystemSource)
                continue;
            float reading = view.ReadSingle(entry + EntryValue);
            if (reading >= -30 && reading <= 150 && (!hottest.HasValue || reading > hottest.Value))
                hottest = reading;
        }
        // A aplicação pode atualizar o mapeamento enquanto lemos. A próxima coleta tenta de novo.
        return view.ReadUInt32(0) == Signature && view.ReadUInt32(20) == sampledAt ? hottest : null;
    }

    public static uint GetForegroundProcessId()
    {
        IntPtr window = GetForegroundWindow();
        uint processId;
        return window != IntPtr.Zero && GetWindowThreadProcessId(window, out processId) != 0
                   ? processId
                   : 0;
    }

    public static double? GetForegroundFps(uint foregroundPid)
    {
        if (foregroundPid == 0)
            return null;

        const uint FILE_MAP_READ = 0x0004;
        // A assinatura ASCII do RTSS v2 é lida como um inteiro de 32 bits em little-endian.
        const uint RTSS_SIGNATURE = 0x52545353;
        IntPtr mapping = OpenFileMapping(FILE_MAP_READ, false, "RTSSSharedMemoryV2");
        if (mapping == IntPtr.Zero)
            return null;

        IntPtr view = IntPtr.Zero;
        try
        {
            view = MapViewOfFile(mapping, FILE_MAP_READ, 0, 0, UIntPtr.Zero);
            if (view == IntPtr.Zero ||
                unchecked((uint)Marshal.ReadInt32(view, 0)) != RTSS_SIGNATURE)
                return null;
            if (unchecked((uint)Marshal.ReadInt32(view, 4)) < 0x00020000)
                return null;

            int entrySize = Marshal.ReadInt32(view, 8);
            int arrayOffset = Marshal.ReadInt32(view, 12);
            int entryCount = Marshal.ReadInt32(view, 16);
            if (entrySize < 284 || entrySize > 1048576 || arrayOffset < 36 || entryCount < 0 ||
                entryCount > 256)
                return null;
            if ((long)arrayOffset + (long)entrySize * entryCount > 67108864)
                return null;

            // O helper captura o PID uma vez e lê a entrada correspondente no RTSS.
            for (int i = 0; i < entryCount; i++)
            {
                long offset = (long)arrayOffset + (long)i * entrySize;
                IntPtr entry = new IntPtr(view.ToInt64() + offset);
                if (unchecked((uint)Marshal.ReadInt32(entry, 0)) != foregroundPid)
                    continue;

                uint frameTime = unchecked((uint)Marshal.ReadInt32(entry, 280));
                uint endTime = unchecked((uint)Marshal.ReadInt32(entry, 272));
                uint age = unchecked((uint)Environment.TickCount) - endTime;
                if (age > 3000)
                    return null;
                if (frameTime > 0)
                    return Math.Round(1000000.0 / frameTime, 1);

                uint startTime = unchecked((uint)Marshal.ReadInt32(entry, 268));
                uint frames = unchecked((uint)Marshal.ReadInt32(entry, 276));
                uint elapsed = unchecked(endTime - startTime);
                if (elapsed > 0 && elapsed <= 5000 && frames > 0)
                    return Math.Round(1000.0 * frames / elapsed, 1);
                return null;
            }
            return null;
        }
        finally
        {
            if (view != IntPtr.Zero)
                UnmapViewOfFile(view);
            CloseHandle(mapping);
        }
    }
}
