using System;
using System.Globalization;
using System.IO;
using System.ServiceProcess;
using System.Threading;
using LibreHardwareMonitor.Hardware;

// O serviço não aceita comandos. A saída contém apenas horário e temperatura.
internal sealed class CpuTemperatureService : ServiceBase
{
    private static readonly string[] PackageSensors = { "Core (Tdie)", "Core (Tctl/Tdie)",
                                                        "CPU Package" };
    private readonly string samplePath =
        Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "cpu-temperature.txt");
    private readonly ManualResetEvent stop = new ManualResetEvent(false);
    private Thread worker;

    private CpuTemperatureService()
    {
        ServiceName = "MyJarvisWallpaperCpuTemperature";
        CanStop = true;
        AutoLog = false;
    }

    public static void Main()
    {
        ServiceBase.Run(new CpuTemperatureService());
    }

    protected override void OnStart(string[] args)
    {
        // O acesso ao hardware fica fora da thread de controle do serviço Windows.
        worker = new Thread(Collect) { IsBackground = true, Name = "Jarvis CPU temperature" };
        worker.Start();
    }

    protected override void OnStop()
    {
        // Sinaliza a coleta antes de aguardar seu encerramento.
        stop.Set();
        if (worker != null)
            worker.Join(3000);
    }

    private void Collect()
    {
        // Reaproveita a conexão enquanto saudável e recua após falha do provedor.
        while (!stop.WaitOne(0))
        {
            var computer = new Computer { IsCpuEnabled = true };
            try
            {
                computer.Open();
                while (!stop.WaitOne(0))
                {
                    double? value = null;
                    foreach (var hardware in computer.Hardware)
                    {
                        if (hardware.HardwareType != HardwareType.Cpu)
                            continue;
                        hardware.Update();
                        var reading = ReadPackage(hardware);
                        if (reading.HasValue && (!value.HasValue || reading.Value > value.Value))
                            value = reading;
                    }
                    if (value.HasValue && !stop.WaitOne(0))
                        Publish(value.Value);
                    if (stop.WaitOne(2000))
                        break;
                }
            }
            catch (Exception)
            {
                // Evita repetir inicialização a cada coleta. O helper descarta dados antigos.
                if (stop.WaitOne(30000))
                    break;
            }
            finally
            {
                try
                {
                    computer.Close();
                }
                catch (Exception)
                {
                }
            }
        }
    }

    private static double? ReadPackage(IHardware hardware)
    {
        // Usa sensores identificados como temperatura do processador inteiro.
        foreach (string name in PackageSensors)
        {
            foreach (var sensor in hardware.Sensors)
            {
                if (sensor.SensorType != SensorType.Temperature ||
                    !string.Equals(sensor.Name, name, StringComparison.OrdinalIgnoreCase))
                    continue;
                float? value = sensor.Value;
                if (value.HasValue && value.Value > 0 && value.Value <= 150)
                    return value.Value;
            }
        }
        return null;
    }

    private void Publish(double value)
    {
        string temporary = samplePath + ".new";
        string sample =
            DateTimeOffset.UtcNow.ToUnixTimeSeconds().ToString(CultureInfo.InvariantCulture) + "|" +
            value.ToString("F1", CultureInfo.InvariantCulture);
        File.WriteAllText(temporary, sample, System.Text.Encoding.ASCII);
        if (File.Exists(samplePath))
            File.Replace(temporary, samplePath, null);
        else
            File.Move(temporary, samplePath);
    }
}
