using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Net.Http;
using System.Text;
using System.Text.Json;
using System.Threading;
using NUnit.Framework;
using OpenQA.Selenium;
using OpenQA.Selenium.Appium;
using OpenQA.Selenium.Interactions;

namespace Bsn.Core.UiTests
{
    /// <summary>
    /// A session with an Appium server, on the official client for .NET
    /// (Appium.WebDriver). AppiumDriver is abstract where a session is made,
    /// and takes capabilities where its Windows class takes options: one
    /// concrete class answers for both desktop drivers - the capabilities
    /// say which.
    /// </summary>
    internal sealed class DesktopDriver : AppiumDriver
    {
        public DesktopDriver(Uri remoteAddress, ICapabilities capabilities, TimeSpan commandTimeout)
            : base(remoteAddress, capabilities, commandTimeout)
        {
        }
    }

    /// <summary>The Appium server the tests are told of, in BSN_APPIUM_URL.</summary>
    internal static class AppiumServer
    {
        public const string Variable = "BSN_APPIUM_URL";

        /// <summary>The address the variable names, or null where it names none.</summary>
        public static Uri Address()
        {
            var value = Environment.GetEnvironmentVariable(Variable);
            return Uri.TryCreate(value, UriKind.Absolute, out var address) ? address : null;
        }

        /// <summary>Whether a server answers at the address, and says it is ready.</summary>
        public static bool Answers(Uri address)
        {
            try
            {
                using var client = new HttpClient { Timeout = TimeSpan.FromSeconds(5) };
                using var answer = JsonDocument.Parse(client.GetStringAsync(new Uri(address, "status")).GetAwaiter().GetResult());
                return answer.RootElement.TryGetProperty("value", out var value)
                    && value.TryGetProperty("ready", out var ready)
                    && ready.GetBoolean();
            }
            catch (Exception)
            {
                return false;
            }
        }
    }

    /// <summary>
    /// The help window of this process, seen through a driver: how a control
    /// is found, how the search box says what it holds, and the keys.
    ///
    /// On Windows the driver (WinCore) attaches to one top-level window by
    /// its handle, and reads the window through UI Automation, where every
    /// control carries an AutomationId. On Linux the driver attaches to the
    /// process, and reads the window through AT-SPI, which shows no id for
    /// a widget made in code: there a control is found by what AT-SPI does
    /// report, its name, its role and its place in the tree.
    ///
    /// Measured, and done so here:
    /// - Typing answers when the driver has injected the keys, not when the
    ///   window has made them into text. Nothing of the search is read
    ///   before <see cref="WaitForSearch"/> has answered for the box.
    /// - Ctrl with a letter is the driver's own key command on Windows, and
    ///   the W3C actions on Linux.
    /// - "windows: getFocusedElement" is no command of the WinCore driver:
    ///   who has the keyboard is read through UI Automation there.
    /// </summary>
    internal sealed class HelpWindowSession : IDisposable
    {
        private readonly DesktopDriver _driver;

        private static readonly Dictionary<string, string> LinuxXPaths = new Dictionary<string, string>
        {
            ["HelpFindLabel"] = "//label[@name='Find:']",
            ["HelpSearch"] = "//panel[label[@name='Find:']]/text",
            ["HelpPrevious"] = "//button[@name='Previous']",
            ["HelpNext"] = "//button[@name='Next']",
            ["HelpMatchCount"] = "//panel[label[@name='Find:']]/label[2]",
            ["HelpDocument"] = "//scroll_pane/text",
        };

        private HelpWindowSession(DesktopDriver driver)
        {
            _driver = driver;
            _driver.Manage().Timeouts().ImplicitWait = TimeSpan.FromSeconds(10);
        }

        public static bool OnWindows
        {
            get
            {
#if BSN_UITESTS_WINDOWS
                return true;
#else
                return false;
#endif
            }
        }

        /// <summary>
        /// Attaches to the window of this process that carries the title.
        /// On Windows the window is waited for until it is there.
        /// </summary>
        public static HelpWindowSession Attach(string title)
        {
            var options = new AppiumOptions();
#if BSN_UITESTS_WINDOWS
            // The driver attaches to one top-level window, by its handle.
            options.PlatformName = "Windows";
            options.AutomationName = "Wincore";
            options.AddAdditionalAppiumOption("appium:appTopLevelWindow", "0x" + NativeHandle(title).ToString("X"));
            options.AddAdditionalAppiumOption("appium:shouldCloseApp", false);
#else
            // The driver attaches to the process: its windows all belong to the session.
            options.PlatformName = "linux";
            options.AutomationName = "Linux";
            options.AddAdditionalAppiumOption("appium:processId", Environment.ProcessId);
            options.AddAdditionalAppiumOption("appium:launchTimeout", 30000);
#endif

            return new HelpWindowSession(new DesktopDriver(AppiumServer.Address(), options.ToCapabilities(), TimeSpan.FromMinutes(3)));
        }

#if BSN_UITESTS_WINDOWS
        // The handle of the top-level window of this process with the title,
        // through UI Automation, waited for until it is there: what the
        // WinCore driver attaches to.
        private static int NativeHandle(string title)
        {
            var condition = new System.Windows.Automation.AndCondition(
                new System.Windows.Automation.PropertyCondition(System.Windows.Automation.AutomationElement.ProcessIdProperty, Environment.ProcessId),
                new System.Windows.Automation.PropertyCondition(System.Windows.Automation.AutomationElement.NameProperty, title));
            for (var attempt = 0; attempt < 100; attempt++)
            {
                var window = System.Windows.Automation.AutomationElement.RootElement.FindFirst(System.Windows.Automation.TreeScope.Children, condition);
                if (window != null)
                {
                    return window.Current.NativeWindowHandle;
                }

                Thread.Sleep(100);
            }

            throw new InvalidOperationException("No window named \"" + title + "\" of this process came up within 10 seconds.");
        }
#endif

        /// <summary>
        /// '' when the help window of this process is the window that has
        /// the keyboard, and the reason when it is not.
        ///
        /// These tests type as a user does, and both drivers inject real
        /// input, which reaches whichever window of the desktop has the
        /// keyboard. On a runner nobody sits at it; on the desktop of
        /// somebody who is working there, nothing must be sent: a test must
        /// never type into a window of someone's work. So it is asked first,
        /// and only looked at: the keyboard is not taken from another window.
        ///
        /// On Windows the answer is waited for, a moment: a window just
        /// shown is not at once the one that has the keyboard, and "no
        /// element has it" is no answer to type on - the keys would go to
        /// whichever window is in front when they arrive. Only a window of
        /// this process having the keyboard is a yes.
        /// </summary>
        public string InputOwner()
        {
#if BSN_UITESTS_WINDOWS
            for (var attempt = 0; attempt < 50; attempt++)
            {
                string owner;
                try
                {
                    var focused = System.Windows.Automation.AutomationElement.FocusedElement;
                    if (focused == null)
                    {
                        Thread.Sleep(100);
                        continue;
                    }

                    if (focused.Current.ProcessId == Environment.ProcessId)
                    {
                        return string.Empty;
                    }

                    owner = "another window has the keyboard focus (\"" + focused.Current.Name + "\"): the test will not type into it.";
                }
                catch (System.Windows.Automation.ElementNotAvailableException)
                {
                    // The element that had the keyboard went meanwhile: asked again.
                    Thread.Sleep(100);
                    continue;
                }

                return owner;
            }

            return "no window of this process got the keyboard within 5 seconds: the test will not type into whichever window has it.";
#else
            try
            {
                _driver.SwitchTo().ActiveElement();
                return string.Empty;
            }
            catch (WebDriverException e)
            {
                return "no window of the application under test has the keyboard focus: " + e.Message;
            }
#endif
        }

        /// <summary>A control of the window, by the AutomationId it carries on Windows.</summary>
        public IWebElement Control(string automationId)
        {
            if (OnWindows)
            {
                return _driver.FindElement(MobileBy.AccessibilityId(automationId));
            }

            // XPath, not Selenium's By.Name: that sends a CSS selector,
            // which the Linux driver does not have.
            return _driver.FindElement(By.XPath(LinuxXPaths[automationId]));
        }

        /// <summary>The attribute by which the driver says what the search box holds.</summary>
        private static string SearchTextAttribute => OnWindows ? "Value" : "text";

        /// <summary>What the search box holds.</summary>
        public string SearchText => Control("HelpSearch").GetAttribute(SearchTextAttribute) ?? string.Empty;

        /// <summary>
        /// Waits until the search box holds exactly the text given, and
        /// fails the test when it never does within the time given.
        /// </summary>
        public void WaitForSearch(string text, int milliseconds = 20000)
        {
            var clock = Stopwatch.StartNew();
            string held = null;
            while (true)
            {
                held = SearchText;
                if (held == text)
                {
                    return;
                }

                if (clock.ElapsedMilliseconds >= milliseconds)
                {
                    break;
                }

                Thread.Sleep(100);
            }

            throw new AssertionException("The search box does not hold [" + text + "] after " + milliseconds + " ms; it holds [" + held + "]. The keyboard: " + KeyboardIsAt() + ".");
        }

        /// <summary>Where the keyboard is, for a message: which element of which window has it.</summary>
        public string KeyboardIsAt()
        {
#if BSN_UITESTS_WINDOWS
            var focused = System.Windows.Automation.AutomationElement.FocusedElement;
            return focused == null
                ? "no element has the keyboard focus"
                : "\"" + focused.Current.Name + "\" of process " + focused.Current.ProcessId + (focused.Current.ProcessId == Environment.ProcessId ? " (this one)" : " (not this one)");
#else
            try
            {
                var active = _driver.SwitchTo().ActiveElement();
                return "the " + active.GetAttribute("role") + " \"" + active.GetAttribute("name") + "\" of the window of this process";
            }
            catch (WebDriverException e)
            {
                return "no element has the keyboard focus (" + e.Message + ")";
            }
#endif
        }

        /// <summary>Waits until the search box holds anything at all; answers false when it never does.</summary>
        public bool WaitForAnySearch(int milliseconds = 10000)
        {
            var clock = Stopwatch.StartNew();
            while (clock.ElapsedMilliseconds < milliseconds)
            {
                Thread.Sleep(200);
                if (!string.IsNullOrEmpty(SearchText))
                {
                    return true;
                }
            }

            return false;
        }

        public void PressEnter() => new Actions(_driver).SendKeys(Keys.Enter).Perform();

        public void PressEscape() => new Actions(_driver).SendKeys(Keys.Escape).Perform();

        public void PressTab() => new Actions(_driver).SendKeys(Keys.Tab).Perform();

        public void PressShiftTab() => new Actions(_driver).KeyDown(Keys.Shift).SendKeys(Keys.Tab).KeyUp(Keys.Shift).Perform();

        public void SelectAll() => Chord('a');

        public void Copy() => Chord('c');

        public void Paste() => Chord('v');

        // Ctrl held while a letter is tapped.
        private void Chord(char letter)
        {
            if (!OnWindows)
            {
                new Actions(_driver).KeyDown(Keys.Control).SendKeys(letter.ToString()).KeyUp(Keys.Control).Perform();
                return;
            }

            // The driver's own key command, as it documents it: virtual-key
            // codes, Ctrl down, the letter down and up, Ctrl up (A is 0x41).
            var code = (int)char.ToUpperInvariant(letter);
            var actions = new List<object>
            {
                new Dictionary<string, object> { ["virtualKeyCode"] = 0x11, ["down"] = true },
                new Dictionary<string, object> { ["virtualKeyCode"] = code, ["down"] = true },
                new Dictionary<string, object> { ["virtualKeyCode"] = code, ["down"] = false },
                new Dictionary<string, object> { ["virtualKeyCode"] = 0x11, ["down"] = false },
            };
            _driver.ExecuteScript("windows: keys", new Dictionary<string, object> { ["actions"] = actions });
        }

        /// <summary>
        /// Windows (WinCore): gives an element the keyboard focus, as
        /// "windows: setFocus" does, through UI Automation: no pointer is
        /// moved and nothing is clicked.
        /// </summary>
        public void Focus(IWebElement element)
        {
            _driver.ExecuteScript("windows: setFocus", element);
            Thread.Sleep(200);
        }

        /// <summary>
        /// Puts the keyboard in the search box, and answers whether it is
        /// there. On Windows the driver sets the focus. On Linux the box is
        /// clicked, as a user clicks into it; where the keyboard is not
        /// there afterwards, it walks back with Shift+Tab from wherever it
        /// is to the text that is a line high.
        /// </summary>
        public bool KeyboardToSearch(IWebElement search)
        {
            if (OnWindows)
            {
                Focus(search);
                return true;
            }

            search.Click();
            return KeyboardIsInLineHighText() || KeyboardBackToSearch();
        }

        // Whether the element that has the keyboard is a text one line high:
        // the search box (the document is a text too, and taller than the
        // window).
        private bool KeyboardIsInLineHighText()
        {
            for (var attempt = 0; attempt < 10; attempt++)
            {
                var active = ActiveElementOrNull();
                if (active != null && active.GetAttribute("role") == "text" && Height(active) < 100)
                {
                    return true;
                }

                Thread.Sleep(200);
            }

            return false;
        }

        /// <summary>
        /// Linux: walks the keyboard forward with Tab until the document has
        /// it - the one thing on the way that is tall - from the search box,
        /// where the window opens. The document is never clicked: it is
        /// taller than the window, and a click "on it" would land below the
        /// window.
        /// </summary>
        public bool KeyboardToDocument()
        {
            for (var attempt = 0; attempt < 8; attempt++)
            {
                var active = ActiveElementOrNull();
                if (active != null && Height(active) > 200)
                {
                    return true;
                }

                PressTab();
                Thread.Sleep(300);
            }

            return false;
        }

        /// <summary>
        /// Linux: walks the keyboard back with Shift+Tab until the search box
        /// has it again: the text that is a line high.
        /// </summary>
        public bool KeyboardBackToSearch()
        {
            for (var attempt = 0; attempt < 8; attempt++)
            {
                PressShiftTab();
                Thread.Sleep(300);
                var active = ActiveElementOrNull();
                if (active != null && active.GetAttribute("role") == "text" && Height(active) < 100)
                {
                    return true;
                }
            }

            return false;
        }

        // The height of an element as the driver reports it: the rectangle
        // is a property of the element class, not of its interface.
        private static double Height(IWebElement element) => element.Size.Height;

        /// <summary>The element that has the keyboard focus, or null where none has.</summary>
        private IWebElement ActiveElementOrNull()
        {
            try
            {
                return _driver.SwitchTo().ActiveElement();
            }
            catch (WebDriverException)
            {
                return null;
            }
        }

        /// <summary>Windows (WinCore): what the clipboard of the desktop holds, as base64 of its UTF-8 text; empty where it holds nothing.</summary>
        public string GetClipboardAsBase64()
        {
            var encoded = _driver.ExecuteScript("windows: getClipboard", new Dictionary<string, object> { ["contentType"] = "plaintext" }) as string;
            return encoded ?? string.Empty;
        }

        /// <summary>Windows (WinCore): puts back what <see cref="GetClipboardAsBase64"/> answered.</summary>
        public void SetClipboardFromBase64(string encoded)
        {
            _driver.ExecuteScript("windows: setClipboard", new Dictionary<string, object> { ["b64Content"] = encoded, ["contentType"] = "plaintext" });
        }

        public IReadOnlyList<string> WindowHandles => _driver.WindowHandles;

        public void SwitchToWindow(string handle) => _driver.SwitchTo().Window(handle);

        public void Dispose()
        {
            try
            {
                _driver.Quit();
            }
            catch (Exception)
            {
                // The window of the session may be gone already, by a test that closed it.
            }
        }
    }
}
