using System;
using System.Collections.Generic;
using System.IO;
using Bsn.Core.Interop.Help;
using NUnit.Framework;

namespace Bsn.Core.Tests
{
    /// <summary>
    /// Tests for LinuxDisplay: whether a display is reachable, from the
    /// environment alone. They run on every system, Windows included: the
    /// rules read four variables of the environment and look for two
    /// sockets, and nothing of GTK is in them - GTK ends a process that
    /// cannot open a display, which is why the rules exist.
    /// </summary>
    [TestFixture]
    public class LinuxDisplayTests
    {
        private const string Wayland = "wayland";
        private const string X11 = "x11";

        // Everything the rules read. Each test puts it back as it found it.
        private static readonly string[] Variables = { "GDK_BACKEND", "DISPLAY", "WAYLAND_DISPLAY", "XDG_RUNTIME_DIR" };

        private string[] _saved = Array.Empty<string>();

        // The runtime directories the tests made: an empty one stands for a
        // session without a display, and one gets the sockets.
        private readonly List<string> _runtimeDirectories = new List<string>();

        [SetUp]
        public void SaveTheEnvironment()
        {
            _saved = new string[Variables.Length];
            for (var index = 0; index < Variables.Length; index++)
            {
                _saved[index] = Environment.GetEnvironmentVariable(Variables[index]);
            }
        }

        [TearDown]
        public void RestoreTheEnvironment()
        {
            // In C# a null is a real one: it removes the variable. (In
            // PowerShell 7 it does not: Get-BsnHelp.ShowWindow.Tests.ps1
            // says what does.)
            for (var index = 0; index < Variables.Length; index++)
            {
                Environment.SetEnvironmentVariable(Variables[index], _saved[index]);
            }

            foreach (var directory in _runtimeDirectories)
            {
                Directory.Delete(directory, true);
            }

            _runtimeDirectories.Clear();
        }

        // A session without a display: no Wayland socket and no DISPLAY, and
        // no backend asked for - the GDK_BACKEND of the session the tests run
        // in is not theirs (measured: a session with GDK_BACKEND=wayland, as
        // one starts for a headless compositor, made the tests of the default
        // backends fail). The runtime directory points at an empty folder of
        // the test - unset, it would be that of the user, which no test
        // should depend on. A test that wants a backend sets it after.
        private string WithoutADisplay()
        {
            Environment.SetEnvironmentVariable("GDK_BACKEND", null);
            Environment.SetEnvironmentVariable("DISPLAY", null);
            Environment.SetEnvironmentVariable("WAYLAND_DISPLAY", null);
            var directory = RuntimeDirectory();
            Environment.SetEnvironmentVariable("XDG_RUNTIME_DIR", directory);
            return directory;
        }

        private string RuntimeDirectory()
        {
            var directory = Path.Combine(Path.GetTempPath(), "Bsn.Core-LinuxDisplay-" + Guid.NewGuid().ToString("N"));
            Directory.CreateDirectory(directory);
            _runtimeDirectories.Add(directory);
            return directory;
        }

        // A socket, as a file: what File.Exists answers for one. The folder
        // it lies in is made where it does not exist.
        private static string Socket(params string[] parts)
        {
            var path = Path.Combine(parts);
            Directory.CreateDirectory(Path.GetDirectoryName(path));
            File.WriteAllBytes(path, Array.Empty<byte>());
            return path;
        }

        [Test]
        public void Backends_WithoutTheVariable_AreTheDefaultsOfGdk_WaylandFirst()
        {
            Assert.That(LinuxDisplay.Backends(null), Is.EqualTo(new[] { Wayland, X11 }));
        }

        [Test]
        public void Backends_WithTheVariable_AreTheOnesItNames_InItsOrder()
        {
            Assert.That(LinuxDisplay.Backends("x11"), Is.EqualTo(new[] { X11 }));
            Assert.That(LinuxDisplay.Backends(" X11, Wayland "), Is.EqualTo(new[] { X11, Wayland }), "trimmed, and in lower case: the names GDK knows");
            Assert.That(LinuxDisplay.Backends("x11,"), Is.EqualTo(new[] { X11 }), "nothing after a comma is no backend");
        }

        [TestCase("")]
        [TestCase(" ")]
        [TestCase(",")]
        public void Backends_SetAndNamingNoBackend_IsNoBackend_AndNotTheDefaults(string setting)
        {
            // Set to an empty value is not "not set". Measured on GTK 4.22:
            // with the variable empty, blank or commas only GTK opens no
            // display and ends the process (exit code 1), where without the
            // variable it takes its defaults. So this is no backend, and
            // never the defaults.
            Assert.That(LinuxDisplay.Backends(setting), Is.Empty);
        }

        [TestCase("")]
        [TestCase(" ")]
        [TestCase(",")]
        public void IsReachable_GdkBackendSetToNoBackend_IsNo_WithASessionAtHand_AndNamesTheVariable(string setting)
        {
            // A session at hand: the socket of the compositor and a DISPLAY.
            var runtime = WithoutADisplay();
            Socket(runtime, "wayland-0");
            Socket(runtime, ".X11-unix", "X47");
            Environment.SetEnvironmentVariable("DISPLAY", ":47");
            Environment.SetEnvironmentVariable("GDK_BACKEND", setting);

            var reachable = LinuxDisplay.IsReachable(out var reason);

            Assert.That(reachable, Is.False, "GTK would end the process over it, sockets at hand or not (measured)");
            Assert.That(reason, Does.Contain("GDK_BACKEND"), "the variable is what is wrong, and the reason says so");
            Assert.That(reason, Does.Contain("Remove-Item Env:GDK_BACKEND"), "and what to do");
            Assert.That(reason, Does.Contain("import Bsn.Core again"), "and that the module has to look at the session again: it does so once per import");
            Assert.That(reason, Does.Not.Contain("graphical session"), "the session is not what is wrong");
        }

        [Test]
        public void IsReachable_WithoutADisplay_IsNo_AndSaysWhatIsMissing()
        {
            WithoutADisplay();
            Environment.SetEnvironmentVariable("GDK_BACKEND", X11);

            var reachable = LinuxDisplay.IsReachable(out var reason);

            Assert.That(reachable, Is.False);
            Assert.That(reason, Does.Contain("graphical session"));
            Assert.That(reason, Does.Contain("DISPLAY is not set"), "the X11 backend alone was asked for, and it says what is missing");
        }

        [Test]
        public void IsReachable_WithoutADisplay_TriesBothDefaultBackends_AndSaysEachFinding()
        {
            var runtime = WithoutADisplay();

            var reachable = LinuxDisplay.IsReachable(out var reason);

            Assert.That(reachable, Is.False);
            Assert.That(reason, Does.Contain("the Wayland socket " + Path.Combine(runtime, "wayland-0") + " was not found"), "Wayland first, under the runtime directory, by the name GDK assumes");
            Assert.That(reason, Does.Contain("DISPLAY is not set"), "then X11");
            Assert.That(reason, Does.Contain("set WAYLAND_DISPLAY or DISPLAY"), "and what to set");
            Assert.That(reason, Does.Contain("import Bsn.Core again"), "and that the module has to look at the session again: it does so once per import");
        }

        [Test]
        public void IsReachable_OverTheSocketOfTheCompositor_ByTheNameGdkAssumes()
        {
            var runtime = WithoutADisplay();
            var socket = Socket(runtime, "wayland-0");

            var reachable = LinuxDisplay.IsReachable(out var reason);

            Assert.That(reachable, Is.True, () => reason);
            Assert.That(reason, Is.EqualTo("Wayland, " + socket));
        }

        [Test]
        public void IsReachable_OverTheSocketOfTheCompositor_ByTheNameWAYLAND_DISPLAYGives()
        {
            var runtime = WithoutADisplay();
            var socket = Socket(runtime, "compositor-of-the-test");
            Environment.SetEnvironmentVariable("WAYLAND_DISPLAY", "compositor-of-the-test");
            Environment.SetEnvironmentVariable("GDK_BACKEND", Wayland);

            var reachable = LinuxDisplay.IsReachable(out var reason);

            Assert.That(reachable, Is.True, () => reason);
            Assert.That(reason, Is.EqualTo("Wayland, " + socket));
        }

        [Test]
        public void IsReachable_OverTheX11SocketOfTheDisplay()
        {
            // Display 47: a number no machine a test runs on has a server on.
            var runtime = WithoutADisplay();
            var socket = Socket(runtime, ".X11-unix", "X47");
            Environment.SetEnvironmentVariable("DISPLAY", ":47.0");
            Environment.SetEnvironmentVariable("GDK_BACKEND", X11);

            var reachable = LinuxDisplay.IsReachable(out var reason);

            Assert.That(reachable, Is.True, () => reason);
            Assert.That(reason, Is.EqualTo("X11, " + socket));
        }

        [Test]
        public void IsReachable_DisplayWhoseSocketIsNotThere_IsNo_AndSaysWhich()
        {
            WithoutADisplay();
            Environment.SetEnvironmentVariable("DISPLAY", ":47");
            Environment.SetEnvironmentVariable("GDK_BACKEND", X11);

            var reachable = LinuxDisplay.IsReachable(out var reason);

            Assert.That(reachable, Is.False);
            Assert.That(reason, Does.Contain("the X11 socket of display :47 was not found"));
        }

        [Test]
        public void IsReachable_DisplayOverTheNetwork_CannotBeLookedAtFromHere_AndCountsAsOne()
        {
            WithoutADisplay();
            Environment.SetEnvironmentVariable("DISPLAY", "server.example:5");
            Environment.SetEnvironmentVariable("GDK_BACKEND", X11);

            var reachable = LinuxDisplay.IsReachable(out var reason);

            Assert.That(reachable, Is.True, "the socket is on another machine: nothing here can say it is not there");
            Assert.That(reason, Is.EqualTo("X11, server.example:5, over the network"));
        }

        [Test]
        public void IsReachable_TriesTheBackendsInTheirOrder_TheDefaultsWaylandFirst()
        {
            // Both sockets at hand.
            var runtime = WithoutADisplay();
            var wayland = Socket(runtime, "wayland-0");
            var x11 = Socket(runtime, ".X11-unix", "X47");
            Environment.SetEnvironmentVariable("DISPLAY", ":47");

            Assert.That(LinuxDisplay.IsReachable(out var reason), Is.True, () => reason);
            Assert.That(reason, Is.EqualTo("Wayland, " + wayland), "without GDK_BACKEND: Wayland first");

            Environment.SetEnvironmentVariable("GDK_BACKEND", "x11,wayland");
            Assert.That(LinuxDisplay.IsReachable(out reason), Is.True, () => reason);
            Assert.That(reason, Is.EqualTo("X11, " + x11), "in the order of the variable");

            Environment.SetEnvironmentVariable("GDK_BACKEND", Wayland);
            Assert.That(LinuxDisplay.IsReachable(out reason), Is.True, () => reason);
            Assert.That(reason, Is.EqualTo("Wayland, " + wayland), "one backend named: only that one is tried");
        }

        [Test]
        public void IsReachable_ABackendThisModuleCannotCheck_IsNo_AndSaysWhich_EvenWithADisplayAtHand()
        {
            var runtime = WithoutADisplay();
            Socket(runtime, "wayland-0");
            Socket(runtime, ".X11-unix", "X47");
            Environment.SetEnvironmentVariable("DISPLAY", ":47");
            Environment.SetEnvironmentVariable("GDK_BACKEND", "broadway");

            var reachable = LinuxDisplay.IsReachable(out var reason);

            // Whether that display is there cannot be known from here, and
            // GTK would end the process if it is not: the window is refused.
            Assert.That(reachable, Is.False);
            Assert.That(reason, Does.Contain("'broadway'"));
        }
    }
}
