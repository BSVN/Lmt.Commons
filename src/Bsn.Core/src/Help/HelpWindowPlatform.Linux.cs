#if BSN_HELP_WINDOW_GTK
// The help window on Linux: the GTK4 backend of dotnet/maui-labs, over the
// GTK 4 of the system. The rules here were measured in WSL (Ubuntu 26.04,
// GTK 4.22, pwsh 7.6.5):
//
// - GTK ends the WHOLE PROCESS when it cannot open a display: "Failed to
//   open display", exit code 1 - with the X11 backend and no DISPLAY, with
//   a display that does not exist, and with a Wayland socket that does not
//   exist. Inside pwsh that is the session's shell. So the application is
//   started only when a display is known to be reachable, from the
//   environment alone (LinuxDisplay): nothing of GTK is touched before.
// - With WAYLAND_DISPLAY unset, GDK still finds the compositor: its Wayland
//   backend takes the socket name "wayland-0" by default.
// - Without a hold, Run() returns when the last window closes, and the
//   thread with it; GTK stays on the thread that initialized it, so the
//   thread is held for the life of the process.

// This file is the Linux backend of the net10.0 build. HelpWindowPlatform
// .IsAvailable is false on every other operating system, and nothing here is
// called before it was true; the platform-compatibility analyzer cannot see
// that, so its finding is switched off for the file.
#pragma warning disable CA1416

using System;
using System.Collections.Generic;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;
using Microsoft.Maui.Hosting;
using Microsoft.Maui.LifecycleEvents;
using Microsoft.Maui.Platforms.Linux.Gtk4.Hosting;
using Microsoft.Maui.Platforms.Linux.Gtk4.Platform;

namespace Bsn.Core.Interop.Help
{
    /// <summary>
    /// What the help window needs from its platform on Linux.
    /// </summary>
    internal static class HelpWindowPlatform
    {
        public const string CodeFontFamily = "monospace";

        // Looked at on every question: two calls into GTK's version and a
        // few files. Bsn.Core asks once per instance of the module
        // (Get-BsnHelpWindowState) and keeps that answer.
        public static bool IsAvailable => LoadAvailability().Usable;

        public static string UnavailableReason => LoadAvailability().Reason;

        public static Thread CreateUiThread(ThreadStart start)
        {
            return new Thread(start) { IsBackground = true, Name = "Bsn.Core help window" };
        }

        public static void RunApplication()
        {
            // Before anything of GTK speaks: its warnings would land on the
            // console, which is the user's.
            GtkLog.ToTrace();
            GtkEnvironment.Prepare();
            new GtkApplication().Run(Array.Empty<string>());
        }

        // Work on the thread of the application; false when there is none.
        public static bool TryDispatch(System.Action action)
        {
            var application = Microsoft.Maui.Controls.Application.Current;
            if (application is null)
            {
                return false;
            }

            application.Dispatcher.Dispatch(() => Guard(action));
            return true;
        }

        public static bool IsOnScreen(object platformView)
        {
            return platformView is Gtk.Widget { } widget && widget.GetMapped();
        }

        // The Escape key closes the window, from every widget in it: the
        // controller sees the key before the widget does.
        public static void HookEscape(HelpWindow window, object platformView, System.Action close)
        {
            if (platformView is not Gtk.Widget widget)
            {
                return;
            }

            var controller = Gtk.EventControllerKey.New();
            controller.PropagationPhase = Gtk.PropagationPhase.Capture;
            controller.OnKeyPressed += (sender, args) =>
            {
                if (args.Keyval == Gdk.Constants.KEY_Escape)
                {
                    close();
                    return true;
                }

                return false;
            };
            widget.AddController(controller);
        }

        // An exception in work posted to the UI thread is reported, and ends
        // neither the thread nor the session.
        private static void Guard(System.Action action)
        {
            try
            {
                action();
            }
            catch (Exception ex)
            {
                HelpWindowHost.ReportFailure(ex.GetBaseException().Message);
            }
        }

        private static Availability LoadAvailability()
        {
            if (!OperatingSystem.IsLinux())
            {
                return new Availability(false, "The help window of this module is not offered on this operating system.");
            }

            uint major;
            uint minor;
            try
            {
                // GTK's own version, through its stable ABI (soname libgtk-4.so.1),
                // without initializing anything of it: the backend needs 4.12.
                major = gtk_get_major_version();
                minor = gtk_get_minor_version();
            }
            catch (DllNotFoundException)
            {
                return new Availability(false, "GTK 4 was not found. The help window of this module needs GTK 4.12 or newer as part of the system (the package libgtk-4-1 on Debian and Ubuntu, gtk4 on Fedora).");
            }
            catch (EntryPointNotFoundException)
            {
                return new Availability(false, "GTK 4 was not found. The help window of this module needs GTK 4.12 or newer as part of the system (the package libgtk-4-1 on Debian and Ubuntu, gtk4 on Fedora).");
            }

            if (major < 4 || (major == 4 && minor < 12))
            {
                return new Availability(false, "GTK " + major + "." + minor + " was found; the help window of this module needs GTK 4.12 or newer.");
            }

            if (!LinuxDisplay.IsReachable(out var detail))
            {
                return new Availability(false, "A help window needs a graphical session, and none was found (" + detail + "). Over SSH, forward the session (ssh -X), or set WAYLAND_DISPLAY or DISPLAY.");
            }

            return new Availability(true, string.Empty);
        }

        [DllImport("libgtk-4.so.1")]
        private static extern uint gtk_get_major_version();

        [DllImport("libgtk-4.so.1")]
        private static extern uint gtk_get_minor_version();
    }

    internal readonly record struct Availability(bool Usable, string Reason);

    /// <summary>
    /// What GTK is given before it starts, where its defaults would talk on
    /// the console - which is the user's.
    ///
    /// In WSL (WSLg) the compositor hands a client no render device: GDK
    /// opens EGL for Wayland, Mesa finds no GPU for it and says so on stderr
    /// ("MESA-EGL: warning: failed to get driver name for fd -1" ... "ZINK:
    /// failed to choose pdev"), and GTK falls back to software drawing
    /// anyway. There, and only when the user disabled nothing of the kind,
    /// GDK's OpenGL is switched off up front (GDK_DISABLE=gl, measured: the
    /// messages stop). Everywhere else GTK chooses as it would.
    /// </summary>
    internal static class GtkEnvironment
    {
        private const string Variable = "GDK_DISABLE";
        private const string NoOpenGl = "gl";

        public static void Prepare()
        {
            if (string.IsNullOrEmpty(Environment.GetEnvironmentVariable("WSL_DISTRO_NAME")))
            {
                return;
            }

            var disabled = Environment.GetEnvironmentVariable(Variable) ?? string.Empty;
            if (Array.Exists(disabled.Split(new[] { ',', ' ' }, StringSplitOptions.RemoveEmptyEntries), flag => flag == NoOpenGl))
            {
                return;
            }

            var value = disabled.Length == 0 ? NoOpenGl : disabled + "," + NoOpenGl;

            // Both environments of the process: GTK reads the C one through
            // getenv, and a variable set with Environment.SetEnvironmentVariable
            // does not get there (measured on .NET 10: getenv answers "unset"
            // after it); the managed one is what .NET hands to child processes.
            Environment.SetEnvironmentVariable(Variable, value);
            setenv(Variable, value, 1);
        }

        [DllImport("libc", CharSet = CharSet.Ansi)]
        private static extern int setenv(string name, string value, int overwrite);
    }

    /// <summary>
    /// Where GTK's warnings go. While a window comes up, the backend lays the
    /// page out once on a window that is not sized yet, and GTK reports that
    /// through GLib's log ("Trying to measure GtkEntry for width of 1, but
    /// it needs at least 54", "attempt to allocate ... with width -33"):
    /// by default on stderr, which in pwsh is the user's console. GTK 4 logs
    /// through GLib's structured logging, which goes to a writer function;
    /// the older g_log() goes to a handler. Both are taken here, and send
    /// the warnings and criticals of every domain to the trace listeners
    /// instead. Errors are left to GLib: they end the process, and must
    /// stay visible.
    /// </summary>
    internal static class GtkLog
    {
        private const LogLevelFlags Levels = LogLevelFlags.LevelWarning | LogLevelFlags.LevelCritical;

        // Fields, so that the delegates live as long as the process: GLib
        // calls them from its own threads.
        private static readonly LogFunc Handler = OnLog;
        private static readonly WriterFunc Writer = OnStructuredLog;

        public static void ToTrace()
        {
            g_log_set_writer_func(Writer, IntPtr.Zero, IntPtr.Zero);
            g_log_set_handler(IntPtr.Zero, Levels, Handler, IntPtr.Zero);
        }

        private static void OnLog(IntPtr domain, LogLevelFlags level, IntPtr message, IntPtr userData)
        {
            Trace("GTK", message);
        }

        private static int OnStructuredLog(LogLevelFlags level, IntPtr fields, nuint count, IntPtr userData)
        {
            if ((level & Levels) == 0)
            {
                return g_log_writer_default(level, fields, count, userData);
            }

            var domain = "GTK";
            var message = IntPtr.Zero;
            var size = (nuint)Marshal.SizeOf<LogField>();
            for (nuint index = 0; index < count; index++)
            {
                var field = Marshal.PtrToStructure<LogField>(fields + (int)(index * size));
                var key = Marshal.PtrToStringUTF8(field.Key);
                if (key == "MESSAGE")
                {
                    message = field.Value;
                }
                else if (key == "GLIB_DOMAIN" && Marshal.PtrToStringUTF8(field.Value) is { } name)
                {
                    domain = name;
                }
            }

            Trace(domain, message);
            return 1;
        }

        private static void Trace(string domain, IntPtr message)
        {
            System.Diagnostics.Trace.TraceWarning("{0}: {1}", domain, Marshal.PtrToStringUTF8(message) ?? string.Empty);
        }

        // GLib's structures, as C has them (gmessages.h):
        //   typedef void (*GLogFunc) (const gchar *log_domain, GLogLevelFlags log_level, const gchar *message, gpointer user_data);
        //   typedef GLogWriterOutput (*GLogWriterFunc) (GLogLevelFlags log_level, const GLogField *fields, gsize n_fields, gpointer user_data);
        //   struct _GLogField { const gchar *key; gconstpointer value; gsize length; };
        // G_LOG_WRITER_HANDLED is 1. G_LOG_LEVEL_WARNING is 1 << 4, G_LOG_LEVEL_CRITICAL 1 << 3.
        [StructLayout(LayoutKind.Sequential)]
        private struct LogField
        {
            public IntPtr Key;
            public IntPtr Value;
            public nuint Length;
        }

        [Flags]
        private enum LogLevelFlags
        {
            LevelCritical = 1 << 3,
            LevelWarning = 1 << 4
        }

        [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
        private delegate void LogFunc(IntPtr domain, LogLevelFlags level, IntPtr message, IntPtr userData);

        [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
        private delegate int WriterFunc(LogLevelFlags level, IntPtr fields, nuint count, IntPtr userData);

        [DllImport("libglib-2.0.so.0")]
        private static extern uint g_log_set_handler(IntPtr domain, LogLevelFlags levels, LogFunc handler, IntPtr userData);

        [DllImport("libglib-2.0.so.0")]
        private static extern uint g_log_set_writer_func(WriterFunc writer, IntPtr userData, IntPtr destroy);

        [DllImport("libglib-2.0.so.0")]
        private static extern int g_log_writer_default(LogLevelFlags level, IntPtr fields, nuint count, IntPtr userData);
    }

    /// <summary>
    /// The application of the help windows on GTK: the backend's application,
    /// with what a cmdlet needs of it.
    /// </summary>
    internal sealed class GtkApplication : GtkMauiApplication
    {
        protected override MauiApp CreateMauiApp()
        {
            return MauiApp.CreateBuilder()
                .UseMauiAppLinuxGtk4<HelpWindowApplication>()
                .ConfigureLifecycleEvents(events => events.AddGtk(gtk =>
                {
                    gtk.OnApplicationActivated(application =>
                    {
                        // One hold for the process: without it the application
                        // ends when the last window closes, and GTK cannot be
                        // started again on another thread. The thread lives as
                        // long as the process, as a background thread.
                        application.Hold();
                    });
                }))
                .Build();
        }

        // A cmdlet is no desktop application: it leaves no .desktop entry.
        protected override bool CreateDesktopEntry => false;

        // Every process is its own application on the session bus, or the
        // second pwsh hands its window over to the first. The id has to be a
        // valid D-Bus name, and no element of that may begin with a digit
        // (GTK rejects "io.bsn.bsn-core.1234" and creates no application):
        // hence the letter before the number.
        protected override string ApplicationId => "io.bsn.bsn-core.p" + Environment.ProcessId;
    }

    /// <summary>
    /// Whether a display is reachable, from the environment alone: what GDK
    /// would try, looked at without GDK. With GDK_BACKEND set, the backends
    /// it names, in its order; else the defaults of GDK, Wayland first.
    /// </summary>
    internal static class LinuxDisplay
    {
        private static readonly string[] Defaults = { "wayland", "x11" };

        public static bool IsReachable(out string detail)
        {
            var findings = new List<string>();
            foreach (var backend in Backends())
            {
                switch (backend)
                {
                    case "wayland" when Wayland(findings, out var wayland):
                        detail = wayland;
                        return true;
                    case "x11" when X11(findings, out var x11):
                        detail = x11;
                        return true;
                    case "wayland":
                    case "x11":
                        break;
                    default:
                        findings.Add("the GDK backend '" + backend + "' is not one this module can check");
                        break;
                }
            }

            detail = string.Join("; ", findings);
            return false;
        }

        private static IEnumerable<string> Backends()
        {
            var setting = Environment.GetEnvironmentVariable("GDK_BACKEND");
            if (string.IsNullOrWhiteSpace(setting))
            {
                return Defaults;
            }

            var names = new List<string>();
            foreach (var name in setting.Split(','))
            {
                if (!string.IsNullOrWhiteSpace(name))
                {
                    names.Add(name.Trim().ToLowerInvariant());
                }
            }

            return names.Count == 0 ? Defaults : names;
        }

        // The socket of the compositor: $WAYLAND_DISPLAY under
        // $XDG_RUNTIME_DIR, with the defaults GDK applies when they are
        // unset ("wayland-0", and the runtime directory of the user).
        private static bool Wayland(List<string> findings, out string detail)
        {
            detail = string.Empty;
            var directory = Environment.GetEnvironmentVariable("XDG_RUNTIME_DIR");
            if (string.IsNullOrWhiteSpace(directory))
            {
                directory = "/run/user/" + getuid();
            }

            var name = Environment.GetEnvironmentVariable("WAYLAND_DISPLAY");
            if (string.IsNullOrWhiteSpace(name))
            {
                name = "wayland-0";
            }

            var path = Path.IsPathRooted(name) ? name : Path.Combine(directory, name);
            if (File.Exists(path))
            {
                detail = "Wayland, " + path;
                return true;
            }

            findings.Add("the Wayland socket " + path + " was not found");
            return false;
        }

        // The X server: DISPLAY names a socket of the machine ([/path] :N or
        // unix:N, under /tmp/.X11-unix or $XDG_RUNTIME_DIR/.X11-unix), or a
        // server over the network (host:N), which cannot be looked at from
        // here and counts as reachable.
        private static bool X11(List<string> findings, out string detail)
        {
            detail = string.Empty;
            var display = Environment.GetEnvironmentVariable("DISPLAY");
            if (string.IsNullOrWhiteSpace(display))
            {
                findings.Add("DISPLAY is not set");
                return false;
            }

            var colon = display.LastIndexOf(':');
            if (colon < 0)
            {
                detail = "X11, " + display;
                return true;
            }

            var host = display.Substring(0, colon);
            if (host.Length > 0 && host != "unix")
            {
                detail = "X11, " + display + ", over the network";
                return true;
            }

            var number = display.Substring(colon + 1);
            var dot = number.IndexOf('.');
            if (dot >= 0)
            {
                number = number.Substring(0, dot);
            }

            if (!int.TryParse(number, System.Globalization.NumberStyles.None, System.Globalization.CultureInfo.InvariantCulture, out var index))
            {
                detail = "X11, " + display;
                return true;
            }

            var runtimeDirectory = Environment.GetEnvironmentVariable("XDG_RUNTIME_DIR");
            if (string.IsNullOrWhiteSpace(runtimeDirectory))
            {
                runtimeDirectory = "/run/user/" + getuid();
            }

            foreach (var root in new[] { runtimeDirectory, "/tmp" })
            {
                var path = Path.Combine(root, ".X11-unix", "X" + index);
                if (File.Exists(path))
                {
                    detail = "X11, " + path;
                    return true;
                }
            }

            findings.Add("the X11 socket of display " + display + " was not found");
            return false;
        }

        [DllImport("libc")]
        private static extern uint getuid();
    }
}

#pragma warning restore CA1416
#endif
