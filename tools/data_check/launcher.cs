// GS Data Check.exe: opens data_check.pyw (next to this exe) with pythonw, no console window.
// Build: build_exe.bat (uses the C# compiler that ships with Windows .NET Framework 4).
using System;
using System.Diagnostics;
using System.IO;
using System.Windows.Forms;

static class Launcher {
    [STAThread]
    static void Main(string[] args) {
        string dir = AppDomain.CurrentDomain.BaseDirectory;
        string script = Path.Combine(dir, "data_check.pyw");
        if (!File.Exists(script)) {
            MessageBox.Show("data_check.pyw not found next to this exe:\n" + dir, "GS Data Check", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return;
        }
        try {
            var p = new ProcessStartInfo("pythonw.exe", "\"" + script + "\"");
            p.WorkingDirectory = dir;
            p.UseShellExecute = false;
            Process.Start(p);
        } catch (Exception e) {
            MessageBox.Show("Could not start pythonw.exe (Python 3 on PATH; the window uses Microsoft Edge).\n\n" + e.Message,
                            "GS Data Check", MessageBoxButtons.OK, MessageBoxIcon.Error);
        }
    }
}
