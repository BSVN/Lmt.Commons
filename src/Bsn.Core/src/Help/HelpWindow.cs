using System;
using System.Collections.Generic;
using System.Threading;
using Microsoft.Maui;
using Microsoft.Maui.Controls;
using Microsoft.Maui.Dispatching;

namespace Bsn.Core.Interop.Help
{
    /// <summary>
    /// One help window: a MAUI window over a <see cref="HelpWindowPage"/>,
    /// on the application of <see cref="HelpWindowHost"/>. It answers whether
    /// it is on the screen, closes with the Escape key, and takes itself off
    /// the list of the open windows when it goes.
    /// </summary>
    internal sealed class HelpWindow : Window
    {
        private static readonly TimeSpan Patience = TimeSpan.FromSeconds(10);

        // The open windows, newest last. The UI thread alone touches it.
        private static readonly List<HelpWindow> Open = new List<HelpWindow>();

        private readonly Action<bool, string?>? _report;
        private readonly HelpWindowPage _page;
        private readonly IDispatcherTimer _timer;
        private readonly DateTimeOffset _deadline = DateTimeOffset.UtcNow.Add(Patience);
        private bool _escapeHooked;

        public HelpWindow(string text, string title, Action<bool, string?>? report)
        {
            _report = report;
            Title = title;
            Width = 820;
            Height = 640;
            MinimumWidth = 420;
            MinimumHeight = 240;
            _page = new HelpWindowPage(HelpText.Split(text), title);
            Page = _page;

            // A window is on the screen once its platform view is mapped:
            // looked at every 50 ms, until it is, or until patience ends.
            // The timer is the dispatcher's own (MAUI 10 has no timer class).
            _timer = Dispatcher.CreateTimer();
            _timer.Interval = TimeSpan.FromMilliseconds(50);
            _timer.Tick += OnTick;
            _timer.Start();

            Open.Add(this);
            HelpWindowHost.WindowOpened();
        }

        /// <summary>The window opened last, or null when none is open.</summary>
        public static HelpWindow? Latest => Open.Count == 0 ? null : Open[Open.Count - 1];

        /// <summary>What the window shows: its page, for the UI thread only.</summary>
        public HelpWindowPage PageContent => _page;

        private void OnTick(object? sender, EventArgs e)
        {
            var view = Handler?.PlatformView;
            if (view is not null && HelpWindowPlatform.IsOnScreen(view))
            {
                _timer.Stop();
                if (!_escapeHooked)
                {
                    _escapeHooked = true;
                    HelpWindowPlatform.HookEscape(this, view, RequestClose);
                }

                _report?.Invoke(true, null);
            }
            else if (DateTimeOffset.UtcNow >= _deadline)
            {
                _timer.Stop();
                _report?.Invoke(false, "The window did not appear on the screen within 10 seconds.");
                RequestClose();
            }
        }

        // Through the dispatcher, never from inside a handler of the
        // platform: a window that closes itself while its own key event is
        // being delivered is closed by GTK after that event, not during it.
        private void RequestClose()
        {
            HelpWindowPlatform.TryDispatch(() => Microsoft.Maui.Controls.Application.Current?.CloseWindow(this));
        }

        protected override void OnDestroying()
        {
            Open.Remove(this);
            HelpWindowHost.WindowClosed();
            base.OnDestroying();
        }
    }
}
