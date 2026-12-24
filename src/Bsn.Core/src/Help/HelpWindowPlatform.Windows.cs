#if BSN_HELP_WINDOW_WPF
// The help window on Windows: the WPF backend of dotnet/maui-labs. PowerShell
// 7 ships WPF, so nothing but MAUI ships with the module; WinUI 3, the
// backend of MAUI itself, would need the Windows App SDK runtime and an
// application of its own on the main thread, which a cmdlet cannot give it.

using System;
using System.Threading;
using Microsoft.Maui.Controls.Hosting.WPF;
using Microsoft.Maui.Hosting;
using Microsoft.Maui.Platforms.Windows.WPF;
using Wpf = System.Windows;
namespace Bsn.Core.Interop.Help
{
    /// <summary>
    /// What the help window needs from its platform on Windows.
    /// </summary>
    internal static class HelpWindowPlatform
    {
        public const string CodeFontFamily = "Consolas";

        public static bool IsAvailable => true;

        public static string UnavailableReason => string.Empty;

        // The windowing of WPF is single-threaded: the application, and every
        // window, lives on the thread that created them, and that thread has
        // to be a single-threaded apartment.
        public static Thread CreateUiThread(ThreadStart start)
        {
            var thread = new Thread(start) { IsBackground = true, Name = "Bsn.Core help window" };
            thread.SetApartmentState(ApartmentState.STA);
            return thread;
        }

        public static void RunApplication()
        {
            new WpfApplication().Run();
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
            return platformView is Wpf.Window { IsVisible: true };
        }

        // The Escape key closes the window, from every control in it: the
        // key is looked at before the control gets it.
        public static void HookEscape(HelpWindow window, object platformView, System.Action close)
        {
            if (platformView is not Wpf.Window native)
            {
                return;
            }

            native.PreviewKeyDown += OnPreviewKeyDown;
            return;

            void OnPreviewKeyDown(object sender, System.Windows.Input.KeyEventArgs e)
            {
                if (e.Key == System.Windows.Input.Key.Escape)
                {
                    close();
                }
            }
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
    }

    /// <summary>
    /// The application of the help windows on WPF: a System.Windows.Application
    /// over the MAUI application.
    /// </summary>
    internal sealed class WpfApplication : MauiWPFApplication
    {
        public WpfApplication()
        {
            // The application outlives its last window: a cmdlet opens
            // window after window, as long as the session runs.
            ShutdownMode = Wpf.ShutdownMode.OnExplicitShutdown;
            DispatcherUnhandledException += OnUnhandledException;
        }

        protected override MauiApp CreateMauiApp()
        {
            return MauiApp.CreateBuilder()
                .UseMauiAppWPF<HelpWindowApplication>()
                // The document of the help window is a custom view: its
                // handler is registered here, after the backend's own.
                .ConfigureMauiHandlers(handlers => handlers.AddHandler<HelpDocumentView, HelpDocumentHandler>())
                .Build();
        }

        // An exception on the UI thread ends no session: it is reported, and
        // the thread goes on.
        private void OnUnhandledException(object sender, System.Windows.Threading.DispatcherUnhandledExceptionEventArgs e)
        {
            e.Handled = true;
            HelpWindowHost.ReportFailure(e.Exception.GetBaseException().Message);
        }
    }
}
#endif
