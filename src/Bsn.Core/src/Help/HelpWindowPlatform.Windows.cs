#if BSN_HELP_WINDOW_WPF
// The help window on Windows: the WPF backend of dotnet/maui-labs. PowerShell
// 7 ships WPF, so nothing but MAUI ships with the module; WinUI 3, the
// backend of MAUI itself, would need the Windows App SDK runtime and an
// application of its own on the main thread, which a cmdlet cannot give it.

using System;
using System.Threading;
using Microsoft.Maui;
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

        // The window opens centred on the screen the user is on, as the
        // first window of this module had it (WindowStartupLocation in its
        // XAML; without it, Windows put each one near the top left, one
        // below the other: measured at 182,182 and 208,208). The backend
        // makes its window handler itself for the first window and takes
        // one from the handlers for the next, so a handler of this module
        // would centre every window but the first. Both kinds run the
        // handler's own mapper when they are given the window, before
        // Show(): so the mapper gets one more entry. It is not a property
        // of the window: an entry runs for its name alone.
        private const string CenterKey = "Bsn.Core.CenterOnScreen";
        private static bool _centered;

        public static void CenterWindowsOnScreen()
        {
            if (_centered)
            {
                return;
            }

            _centered = true;
            Microsoft.Maui.Handlers.WPF.WindowHandler.Mapper.Add(CenterKey, (handler, view) =>
            {
                if (view is HelpWindow && handler.PlatformView is Wpf.Window window)
                {
                    window.WindowStartupLocation = Wpf.WindowStartupLocation.CenterScreen;
                }
            });
        }

        // Every control of the window carries an AutomationId, by which a UI
        // test finds it. The WPF backend maps none for its stock controls
        // (measured: the search box had no id in UI Automation), and every
        // handler of it chains to the mapper of the base ViewHandler: so one
        // entry there gives every control its id.
        private static bool _idsMapped;

        public static void MapAutomationIds()
        {
            if (_idsMapped)
            {
                return;
            }

            _idsMapped = true;
            Microsoft.Maui.Handlers.ViewHandler.ViewMapper.Add(nameof(IView.AutomationId), (handler, view) =>
            {
                if (!string.IsNullOrEmpty(view.AutomationId) && handler.PlatformView is Wpf.DependencyObject native)
                {
                    System.Windows.Automation.AutomationProperties.SetAutomationId(native, view.AutomationId);
                }
            });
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
            // Before anything of MAUI starts. The backend runs the mapper of
            // the window handler for its FIRST window before the handlers
            // are configured (measured: with these two in there, the second
            // window opened centred and the first fell back to where Windows
            // puts a window: 78,78, then 130,130).
            HelpWindowPlatform.CenterWindowsOnScreen();
            HelpWindowPlatform.MapAutomationIds();

            // The application outlives its last window: a cmdlet opens
            // window after window, as long as the session runs.
            ShutdownMode = Wpf.ShutdownMode.OnExplicitShutdown;
            DispatcherUnhandledException += OnUnhandledException;
        }

        protected override MauiApp CreateMauiApp()
        {
            return MauiApp.CreateBuilder()
                .UseMauiAppWPF<HelpWindowApplication>()
                .ConfigureMauiHandlers(handlers =>
                {
                    // The document of the help window is a custom view: its
                    // handler is registered here, after the backend's own.
                    handlers.AddHandler<HelpDocumentView, HelpDocumentHandler>();
                })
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
