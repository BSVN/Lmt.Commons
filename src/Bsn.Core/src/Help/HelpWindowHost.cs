using System;
using System.Linq;
using System.Threading;
using Microsoft.Maui;
using Microsoft.Maui.Controls;

namespace Bsn.Core.Interop.Help
{
    /// <summary>
    /// What Bsn.Core calls for the window of Get-BsnHelp -ShowWindow: the help
    /// in a window of its own on .NET MAUI, on the backend of the running
    /// platform (HelpWindowPlatform). PowerShell 7.6 and later only.
    ///
    /// The application runs on one thread of its own, started by the first
    /// window and living as long as the process: the command returns once a
    /// window is on the screen, the console stays free while it is open (as
    /// it does for Get-Help), and window after window opens on that thread.
    /// Measured on Windows (the WPF backend, pwsh 7.7.1) and on Linux (the
    /// GTK4 backend, pwsh 7.6.5):
    ///
    /// - The thread is a background thread, so the process ends with its
    ///   console even with a window open, with the exit code it had.
    /// - The application outlives its last window on purpose: a second
    ///   window would need a second application, and the platform refuses
    ///   that (WPF allows one per process at a time; GTK stays on the thread
    ///   that initialized it). WPF: ShutdownMode.OnExplicitShutdown. GTK:
    ///   one Hold() for the process, without which Run() returns when the
    ///   last window closes.
    /// - On Linux, GTK ends the whole process when it cannot open a display
    ///   ("Failed to open display", exit code 1): the session's shell. So
    ///   nothing of GTK is started before a display is known to be reachable
    ///   from the environment alone (LinuxDisplay).
    /// - The application id on the session bus is one per process and a
    ///   valid D-Bus name: no element of it may begin with a digit.
    /// </summary>
    public static class HelpWindowHost
    {
        private static readonly TimeSpan AnswerTimeout = TimeSpan.FromSeconds(30);
        private static readonly object Gate = new object();

        // The thread of the application: one per process, started by the first window.
        private static Thread? _thread;
        private static ManualResetEventSlim? _started;

        // The window the application starts with, and what it answered.
        private static (string Text, string Title)? _first;
        private static bool _firstShown;

        private static string? _failure;
        private static int _open;

        /// <summary>Whether the window can be shown here: the platform has what it needs.</summary>
        public static bool IsAvailable => HelpWindowPlatform.IsAvailable;

        /// <summary>Why the window cannot be shown here, when it cannot; else an empty string.</summary>
        public static string UnavailableReason => HelpWindowPlatform.IsAvailable ? string.Empty : HelpWindowPlatform.UnavailableReason;

        /// <summary>Why the last window could not be shown, when it could not.</summary>
        public static string? Failure => Volatile.Read(ref _failure);

        /// <summary>The number of help windows open in this process.</summary>
        public static int OpenCount => Volatile.Read(ref _open);

        /// <summary>Whether a text reads right to left (HelpText.ReadsRightToLeft): the question about a help as a whole.</summary>
        public static bool ReadsRightToLeft(string? text)
        {
            return HelpText.ReadsRightToLeft(text);
        }

        /// <summary>
        /// Shows the complete help, as the console renders it, in a window of
        /// its own, and answers once the window is on the screen.
        /// </summary>
        /// <returns>True when the window is on the screen; false, with
        /// <see cref="Failure"/> saying why, when it is not.</returns>
        public static bool Show(string? text, string? title)
        {
            lock (Gate)
            {
                _failure = null;
                if (!HelpWindowPlatform.IsAvailable)
                {
                    _failure = HelpWindowPlatform.UnavailableReason;
                    return false;
                }

                var safeText = text ?? string.Empty;
                var safeTitle = string.IsNullOrEmpty(title) ? "Help" : title!;
                if (_thread is null)
                {
                    return ShowFirst(safeText, safeTitle);
                }

                if (!_started!.IsSet)
                {
                    _failure = "The application of the help window is still starting.";
                    return false;
                }

                return ShowLater(safeText, safeTitle);
            }
        }

        /// <summary>Closes every help window of this process. For the module, when it is removed.</summary>
        public static void CloseAll()
        {
            HelpWindowPlatform.TryDispatch(() =>
            {
                var application = Microsoft.Maui.Controls.Application.Current;
                if (application is null)
                {
                    return;
                }

                foreach (var window in application.Windows.ToArray())
                {
                    application.CloseWindow(window);
                }
            });
        }

        /// <summary>The text of the lines of the window opened last, or an empty string.</summary>
        public static string GetText()
        {
            return Ask(() => HelpWindow.Latest?.PageContent.Text) ?? string.Empty;
        }

        /// <summary>Sets the search of the window opened last, and answers what it says of the search ("3 match(es)").</summary>
        public static string Search(string text)
        {
            return Ask(() =>
            {
                var page = HelpWindow.Latest?.PageContent;
                if (page is null)
                {
                    return null;
                }

                page.Search = text ?? string.Empty;
                return page.MatchCountText;
            }) ?? string.Empty;
        }

        /// <summary>Whether the window opened last is on the screen.</summary>
        public static bool IsOnScreen()
        {
            return Ask(() => (bool?)(HelpWindow.Latest?.Handler?.PlatformView is { } view && HelpWindowPlatform.IsOnScreen(view))) ?? false;
        }

        /// <summary>The texts the search marks in the document of the window opened last, in the order of the help.</summary>
        public static string[] GetMarks()
        {
            var marks = Ask(() => HelpWindow.Latest?.PageContent.Marks);
            return marks is null ? Array.Empty<string>() : marks.ToArray();
        }

        /// <summary>
        /// The match the search of the window opened last is on: -1 while none is chosen (no window, no search, or none moved to yet), else its number among the matches.
        /// </summary>
        public static int CurrentMatch => Ask(() => HelpWindow.Latest?.PageContent.CurrentMatch) ?? -1;

        /// <summary>
        /// Everything the document of the window opened last holds, selected
        /// at once: an empty string when no window is open.
        /// </summary>
        public static string SelectAllText()
        {
            return Ask(() => HelpWindow.Latest?.PageContent.SelectAllText()) ?? string.Empty;
        }

        // === the application and its windows ===

        internal static (string Text, string Title) TakeFirstWindow()
        {
            var first = _first ?? (string.Empty, "Help");
            _first = null;
            return first;
        }

        // Called on the UI thread, without the gate: the thread that shows
        // the first window holds it while it waits.
        internal static void FirstAnswered(bool shown, string? failure)
        {
            _firstShown = shown;
            if (failure is not null)
            {
                Volatile.Write(ref _failure, failure);
            }

            _started?.Set();
        }

        internal static void ReportFailure(string? message)
        {
            if (message is not null)
            {
                Volatile.Write(ref _failure, message);
            }
        }

        internal static void WindowOpened()
        {
            Interlocked.Increment(ref _open);
        }

        internal static void WindowClosed()
        {
            Interlocked.Decrement(ref _open);
        }

        private static bool ShowFirst(string text, string title)
        {
            _first = (text, title);
            _firstShown = false;
            _started = new ManualResetEventSlim(false);
            _thread = HelpWindowPlatform.CreateUiThread(RunApplication);
            _thread.Start();

            if (!_started.Wait(AnswerTimeout))
            {
                _failure = "The application of the help window did not answer within 30 seconds.";
                return false;
            }

            return _firstShown;
        }

        private static bool ShowLater(string text, string title)
        {
            var answer = new ManualResetEventSlim(false);
            var shown = false;
            var dispatched = HelpWindowPlatform.TryDispatch(() =>
            {
                try
                {
                    var window = new HelpWindow(text, title, (ok, failure) =>
                    {
                        shown = ok;
                        ReportFailure(failure);
                        answer.Set();
                    });
                    Microsoft.Maui.Controls.Application.Current!.OpenWindow(window);
                }
                catch (Exception ex)
                {
                    ReportFailure("The window could not be opened: " + ex.GetBaseException().Message);
                    answer.Set();
                }
            });

            if (!dispatched)
            {
                _failure = "The application of the help window is not running.";
                return false;
            }

            if (!answer.Wait(AnswerTimeout))
            {
                _failure = "The window did not open within 30 seconds.";
                return false;
            }

            return shown;
        }

        // The body of the UI thread.
        private static void RunApplication()
        {
            try
            {
                HelpWindowPlatform.RunApplication();
            }
            catch (Exception ex)
            {
                ReportFailure("The application of the help window could not start: " + ex.GetBaseException().Message);
                FirstAnswered(false, Failure);
            }
            finally
            {
                // Also when the application ends one day: nobody waits for it then.
                _started?.Set();
            }
        }

        // Work on the UI thread, and its answer (null when there is no thread
        // to ask, or none came in time).
        private static T? Ask<T>(Func<T> work)
        {
            var answer = new ManualResetEventSlim(false);
            T? result = default;
            if (!HelpWindowPlatform.TryDispatch(() =>
                {
                    try
                    {
                        result = work();
                    }
                    finally
                    {
                        answer.Set();
                    }
                }))
            {
                return default;
            }

            return answer.Wait(AnswerTimeout) ? result : default;
        }
    }

    /// <summary>
    /// The MAUI application of the help windows. It starts with the first
    /// window asked for; every later one is opened on its thread.
    /// </summary>
    internal sealed class HelpWindowApplication : Microsoft.Maui.Controls.Application
    {
        protected override Window CreateWindow(IActivationState? activationState)
        {
            var first = HelpWindowHost.TakeFirstWindow();
            return new HelpWindow(first.Text, first.Title, HelpWindowHost.FirstAnswered);
        }
    }
}
