// Whether a display is reachable on Linux, from the environment alone:
// what GDK would try, looked at without GDK. GTK ends the WHOLE PROCESS
// when it cannot open a display ("Failed to open display", exit code 1,
// nothing else written): the session's shell. So nothing of GTK starts
// before this says yes.
//
// The file is compiled for both targets, Windows included, though only
// Linux asks: the rules read four variables of the environment and look
// for two sockets, and nothing of GTK is in them - so they are unit tested
// on every system (LinuxDisplayTests).

using System;
using System.Collections.Generic;
using System.IO;
using System.Runtime.InteropServices;

namespace Bsn.Core.Interop.Help
{
    /// <summary>
    /// Whether a display is reachable on Linux, from the environment alone.
    /// Public for its tests, as HelpText and HelpSearch are.
    /// </summary>
    public static class LinuxDisplay
    {
        // GDK's own defaults, Wayland first.
        private static readonly string[] Defaults = { "wayland", "x11" };

        /// <summary>
        /// Whether a display is reachable. When one is not, the reason is
        /// the one the user gets, whole.
        /// </summary>
        public static bool IsReachable(out string reason)
        {
            var backends = Backends(Environment.GetEnvironmentVariable("GDK_BACKEND"));
            if (backends.Length == 0)
            {
                // Measured on GTK 4.22, with a Wayland socket and a DISPLAY
                // at hand: GDK_BACKEND set to "", " " or "," ended the
                // process with exit code 1 and wrote nothing. GTK does not
                // fall back to its defaults then - unlike with the variable
                // not set. PowerShell 7 brings a session into this state
                // with [Environment]::SetEnvironmentVariable('GDK_BACKEND',
                // $null), which leaves the variable set to an empty string.
                //
                // The session is looked at once per import of the module
                // (Get-BsnHelpWindowState): a user who fixes it has to
                // import Bsn.Core again, and the reason says so.
                reason = "GDK_BACKEND is set to an empty value, which allows GTK no backend: GTK would end this session over it instead of opening a window. Remove the variable (Remove-Item Env:GDK_BACKEND), or name a backend in it, such as x11 or wayland; then import Bsn.Core again, which looks at the session once per import.";
                return false;
            }

            var findings = new List<string>();
            foreach (var backend in backends)
            {
                switch (backend)
                {
                    case "wayland" when Wayland(findings, out var wayland):
                        reason = wayland;
                        return true;
                    case "x11" when X11(findings, out var x11):
                        reason = x11;
                        return true;
                    case "wayland":
                    case "x11":
                        break;
                    default:
                        findings.Add("the GDK backend '" + backend + "' is not one this module can check");
                        break;
                }
            }

            // The session is looked at once per import of the module
            // (Get-BsnHelpWindowState): a user who forwards a display has to
            // import Bsn.Core again, and the reason says so.
            reason = "A help window needs a graphical session, and none was found (" + string.Join("; ", findings) + "). Over SSH, forward the session (ssh -X), or set WAYLAND_DISPLAY or DISPLAY; then import Bsn.Core again, which looks at the session once per import.";
            return false;
        }

        /// <summary>
        /// The backends GDK would try, in its order: those GDK_BACKEND names
        /// when the variable is set, else the defaults of GDK. A variable
        /// that is set and names no backend (empty, blank, commas only) is
        /// not the same as no variable: the list is empty then, and GTK
        /// opens nothing and ends the process (see IsReachable).
        /// </summary>
        public static string[] Backends(string? setting)
        {
            if (setting is null)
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

            return names.ToArray();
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

            // The sockets of the X servers of a machine lie in the folder of
            // the runtime directory and in /tmp/.X11-unix: that is where the
            // X server puts them, not a choice of this module. Nothing is
            // written or opened there - only existence is asked - and a
            // socket that is not alive costs what no check costs: GTK ends
            // the process. S5443, a finding of SonarCloud's analyzer, asks for
            // a directory that is not publicly writable; for this question
            // there is none, so it is switched off for the loop - with a
            // pragma: the analyzer is not given the finding at all, where a
            // NOSONAR comment only tells the scanner to look away.
#pragma warning disable S5443
            foreach (var root in new[] { runtimeDirectory, "/tmp" })
            {
                var path = Path.Combine(root, ".X11-unix", "X" + index);
                if (File.Exists(path))
                {
                    detail = "X11, " + path;
                    return true;
                }
            }
#pragma warning restore S5443

            findings.Add("the X11 socket of display " + display + " was not found");
            return false;
        }

        // libc, which only Linux has: called where no runtime directory is
        // set, which the tests never leave so on another system.
        [DllImport("libc")]
        private static extern uint getuid();
    }
}
