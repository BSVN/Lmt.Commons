using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Linq;
using System.Text;
using System.Threading;
using Bsn.Core.Interop.Help;
using NUnit.Framework;

namespace Bsn.Core.UiTests
{
    /// <summary>
    /// The help window, driven as a user drives it, through Appium: from
    /// outside, with real input. What the unit tests under tests/csharp ask
    /// the window from within, these tests do to it from without - and as
    /// the window runs in the test's own process, they can hold what the
    /// driver reads against what the window says of itself (HelpWindowHost).
    ///
    /// They need an Appium server with the driver of the platform
    /// (BSN_APPIUM_URL) and, on Linux, GTK_A11Y=atspi in the environment the
    /// tests were started in. Without them the tests say so and are ignored;
    /// CI runs them where there is a server and reads their line of the log
    /// (tests/ui/README.md).
    ///
    /// A test that sends input asks first whether the help window has the
    /// keyboard, and is ignored with the reason when another window has:
    /// both drivers inject real input, which reaches whichever window has
    /// it.
    /// </summary>
    [TestFixture]
    [Category("Appium")]
    [NonParallelizable]
    public class HelpWindowAppiumTests
    {
        private const string Persian = "\u0627\u06CC\u0646 \u06CC\u06A9 \u0645\u062A\u0646 \u0641\u0627\u0631\u0633\u06CC \u0627\u0633\u062A";

        // The complete help, as the console renders it. "help" is in it
        // three times, for Next and Previous to move between.
        private const string Help =
            "NAME\n" +
            "    Get-BsnTest\n" +
            "\n" +
            "SYNOPSIS\n" +
            "    " + Persian + "\n" +
            "    Shows test help.\n" +
            "\n" +
            "DESCRIPTION\n" +
            "    Get-BsnTest helps with the help.\n" +
            "\n" +
            "    Required?                    false\n";

        private HelpWindowSession _session;

        [OneTimeSetUp]
        public void NeedAServer_AndAPlatformThatShowsTheWindow()
        {
            var address = AppiumServer.Address();
            if (address is null)
            {
                Assert.Ignore(AppiumServer.Variable + " names no Appium server. Start one with the driver of this platform; tests/ui/README.md says how.");
            }

            if (!AppiumServer.Answers(address))
            {
                Assert.Ignore("no Appium server answers at " + address + ".");
            }

            if (!HelpWindowHost.IsAvailable)
            {
                Assert.Ignore("the help window cannot be shown here: " + HelpWindowHost.UnavailableReason);
            }

            if (!HelpWindowSession.OnWindows && Environment.GetEnvironmentVariable("GTK_A11Y") != "atspi")
            {
                // GTK publishes its tree to AT-SPI only when it is asked to
                // before it starts, and a variable set in the process does
                // not reach the C environment on Unix: it has to be in the
                // environment dotnet test is started with.
                Assert.Ignore("GTK_A11Y=atspi is not in the environment of the tests: without it GTK publishes no tree to the driver. Start the tests with it.");
            }
        }

        [SetUp]
        public void NoWindowIsLeftOpen()
        {
            CloseWindows();
        }

        [TearDown]
        public void CloseTheSessionAndTheWindows()
        {
            CloseWindows();
        }

        [Test]
        public void TheWindow_AsTheUserSeesIt_HasItsControlsAndTheHelp()
        {
            _session = Show(Help, "First Help");

            Assert.Multiple(() =>
            {
                Assert.That(_session.Control("HelpFindLabel").Text, Is.EqualTo("Find:"));
                Assert.That(_session.Control("HelpPrevious").Text, Is.EqualTo("Previous"));
                Assert.That(_session.Control("HelpNext").Text, Is.EqualTo("Next"));
                Assert.That(_session.SearchText, Is.Empty, "nothing is searched for yet");
                Assert.That(_session.Control("HelpMatchCount").Text, Is.Null.Or.Empty, "no search, no count");
            });

            // The document is the help, as the window was handed it: its
            // lines, the Persian one in its script.
            var shown = Lines(_session.Control("HelpDocument").Text);
            Assert.That(shown, Is.EqualTo(Lines(Help)));
            Assert.That(PersianLetters(string.Join("\n", shown)), Is.EqualTo(PersianLetters(Persian)));

            // What the driver reads is what the window says of itself.
            Assert.That(Lines(HelpWindowHost.GetText()), Is.EqualTo(shown));

            // ReadsRightToLeft is asked of a text by its words of a right-to-left script: of the Persian line, the answer is yes.
            Assert.That(HelpWindowHost.ReadsRightToLeft(Persian), Is.True, "the Persian line reads right to left");
        }

        [Test]
        public void TypingInTheSearch_CountsAsTheUserTypes_AndNothingForAWordThatIsNotThere()
        {
            _session = Show(Help, "Search Help", keyboard: true);
            var search = _session.Control("HelpSearch");
            var count = _session.Control("HelpMatchCount");

            RequireKeyboardInSearch();
            search.SendKeys("help");
            _session.WaitForSearch("help");
            var shown = count.Text;
            Assert.That(shown, Does.Match(@"^\d+ match\(es\)$"), "the window says how many matches the search has");
            Assert.That(int.Parse(shown.Split(' ')[0]), Is.EqualTo(3), "three lines of the help say help");
            Assert.That(HelpWindowHost.Search("help"), Is.EqualTo(shown), "what the driver reads is what the window says of itself");

            // Another word after the first narrows the search as the user
            // goes on typing, and a word that is not in the help leaves nothing.
            search.SendKeys(" nothing-of-this-at-all");
            _session.WaitForSearch("help nothing-of-this-at-all");
            Assert.That(count.Text, Is.EqualTo("0 match(es)"));

            search.Clear();
            _session.WaitForSearch(string.Empty);
            Assert.That(count.Text, Is.Null.Or.Empty, "the search box is empty again");
        }

        [Test]
        public void NextPreviousAndEnter_MoveFromMatchToMatch_AndTheWindowStays()
        {
            _session = Show(Help, "Move Help", keyboard: true);
            var search = _session.Control("HelpSearch");
            var count = _session.Control("HelpMatchCount");
            RequireKeyboardInSearch();
            search.SendKeys("help");
            _session.WaitForSearch("help");
            var shown = count.Text;
            Assert.That(HelpWindowHost.CurrentMatch, Is.EqualTo(-1), "nothing is moved to yet");

            // As a user does it: the buttons first.
            _session.Control("HelpNext").Click();
            Assert.That(() => HelpWindowHost.CurrentMatch, Is.EqualTo(0).After(10000).PollEvery(50), "Next moves to the first match");
            _session.Control("HelpNext").Click();
            Assert.That(() => HelpWindowHost.CurrentMatch, Is.EqualTo(1).After(10000).PollEvery(50), "and then to the second");
            _session.Control("HelpPrevious").Click();
            Assert.That(() => HelpWindowHost.CurrentMatch, Is.EqualTo(0).After(10000).PollEvery(50), "Previous moves back");

            // Then Enter in the search box, which is Next: the keyboard is
            // put back there first, as a user clicks into the box.
            RequireKeyboardInSearch();
            _session.PressEnter();
            Assert.That(() => HelpWindowHost.CurrentMatch, Is.EqualTo(1).After(10000).PollEvery(50),
                () => "Enter in the search box is Next; the keyboard: " + _session.KeyboardIsAt()
                    + "; the window says of its search: [" + HelpWindowHost.Search("help") + "], match " + HelpWindowHost.CurrentMatch
                    + "; the box as the driver reads it: [" + _session.SearchText + "]");

            Assert.Multiple(() =>
            {
                Assert.That(count.Text, Is.EqualTo(shown), "moving from match to match changes nothing of the search");
                Assert.That(_session.SearchText, Is.EqualTo("help"));
                Assert.That(_session.Control("HelpDocument").Text, Does.Contain("Get-BsnTest"), "the window stays open");
            });
        }

        [Test]
        public void Escape_ClosesTheWindow_AndTheProcessLivesOnToOpenAnother()
        {
            _session = Show(Help, "Escape Help", keyboard: true);

            _session.PressEscape();
            Assert.That(() => HelpWindowHost.OpenCount, Is.EqualTo(0).After(15000).PollEvery(100), "Escape closes the window, from wherever the user is in it");

            // The process lives on - here it is the one the tests run in -
            // and opens another window.
            _session.Dispose();
            _session = null;
            _session = Show(Help, "After Escape Help");
            Assert.That(_session.Control("HelpDocument").Text, Does.Contain("Get-BsnTest"));
        }

        [Test]
        public void EverythingSelectedAtOnce_IsCopied_AndPastesBack()
        {
            _session = Show(Help, "Copy Help", keyboard: true);
            var document = _session.Control("HelpDocument");
            var text = Lines(document.Text);
            var search = _session.Control("HelpSearch");

            // The document takes the keyboard as it does for a user who
            // never touches the mouse: the driver sets the focus on Windows,
            // the keyboard walks there with Tab on Linux. No click: the
            // document is taller than the window, and a click "on it" lands
            // below the window.
            if (HelpWindowSession.OnWindows)
            {
                _session.Focus(document);
            }
            else if (!_session.KeyboardToDocument())
            {
                Assert.Ignore("the document does not take the keyboard focus in this session");
            }

            // The clipboard of the desktop is used, as any copy uses it: on
            // Windows what it held is put back at the end; on Linux the
            // driver's clipboard needs an extension of the desktop that a
            // test does not install, so the copy is proven by pasting it.
            var clipboardBefore = HelpWindowSession.OnWindows ? _session.GetClipboardAsBase64() : null;
            try
            {
                _session.SelectAll();
                _session.Copy();

                if (HelpWindowSession.OnWindows)
                {
                    // Everything selected at once is the help: read where the copy landed.
                    var copied = string.Empty;
                    var clock = Stopwatch.StartNew();
                    while (clock.ElapsedMilliseconds < 10000 && copied.Length == 0)
                    {
                        Thread.Sleep(200);
                        var encoded = _session.GetClipboardAsBase64();
                        if (encoded.Length > 0 && encoded != clipboardBefore)
                        {
                            copied = Encoding.UTF8.GetString(Convert.FromBase64String(encoded));
                        }
                    }

                    Assert.That(Lines(copied), Is.EqualTo(text), "everything selected at once is the help, copied as the text it is");
                }

                // Back to the search box, as the keyboard goes there, and empty.
                if (!_session.KeyboardToSearch(search))
                {
                    Assert.Ignore("the keyboard does not come back to the search box in this session");
                }

                search.Clear();
                _session.Paste();
                Assert.That(_session.WaitForAnySearch(), Is.True, "the search box holds the paste");

                // A search box of WPF takes one line of a pasted text; a
                // search box of GTK takes a text of many lines as one.
                var pasted = _session.SearchText;
                Assert.That(pasted, Does.StartWith(text[0]), () => "the search box holds the copy, from its first line on; it holds [" + pasted + "]");
                if (!HelpWindowSession.OnWindows)
                {
                    Assert.That(Lines(pasted), Is.EqualTo(text), "the search box of GTK takes a text of many lines as one: the whole help is in it");
                }
            }
            finally
            {
                if (!string.IsNullOrEmpty(clipboardBefore))
                {
                    try
                    {
                        _session.SetClipboardFromBase64(clipboardBefore);
                    }
                    catch (Exception)
                    {
                        // What the clipboard held could not be put back.
                    }
                }
            }
        }

        [Test]
        public void ASecondWindow_OpensBesideTheFirst_EachWithItsOwnHelp()
        {
            _session = Show(Help, "First Help");
            const string second = "second window\n\n    It is the second.\n";
            Assert.That(HelpWindowHost.Show(second, "Second Help"), Is.True, () => "the second window was not shown: " + HelpWindowHost.Failure);
            Assert.That(HelpWindowHost.OpenCount, Is.EqualTo(2), "two windows of the one process");

            if (HelpWindowSession.OnWindows)
            {
                // One session per window on Windows: the driver attaches to a
                // top-level window.
                using var other = HelpWindowSession.Attach("Second Help");
                Assert.Multiple(() =>
                {
                    Assert.That(other.Control("HelpDocument").Text, Does.Contain("second window"), "the second window shows the help it was asked for");
                    Assert.That(other.Control("HelpDocument").Text, Does.Not.Contain("Get-BsnTest"), "and not that of the first");
                    Assert.That(_session.Control("HelpDocument").Text, Does.Contain("Get-BsnTest"), "the first window keeps its own help");
                });
            }
            else
            {
                // One session, both windows, on Linux: each window is a handle.
                var handles = _session.WindowHandles;
                Assert.That(handles, Has.Count.EqualTo(2), "two windows of the one process");
                var documents = new List<string>();
                foreach (var handle in handles)
                {
                    _session.SwitchToWindow(handle);
                    documents.Add(_session.Control("HelpDocument").Text);
                }

                Assert.That(documents, Has.Some.Contains("second window") & Has.Some.Contains("Get-BsnTest"), "each window shows the help it was asked for");
            }
        }

        // Shows a window and attaches to it. With keyboard: the input of the
        // test goes to whichever window of the desktop has the keyboard, so
        // it is asked first whether that is this window; another one, and
        // the test is ignored with the reason (HelpWindowSession.InputOwner).
        private HelpWindowSession Show(string text, string title, bool keyboard = false)
        {
            Assert.That(HelpWindowHost.Show(text, title), Is.True, () => "the window was not shown: " + HelpWindowHost.Failure);
            var session = HelpWindowSession.Attach(title);
            if (keyboard)
            {
                var owner = session.InputOwner();
                if (owner.Length > 0)
                {
                    session.Dispose();
                    Assert.Ignore(owner);
                }
            }

            return session;
        }

        // Puts the keyboard in the search box before anything is typed
        // there, or the test is ignored with the reason: where it cannot be
        // put, nothing is typed.
        private void RequireKeyboardInSearch()
        {
            if (!_session.KeyboardToSearch(_session.Control("HelpSearch")))
            {
                Assert.Ignore("the keyboard does not come to the search box in this session");
            }
        }

        private void CloseWindows()
        {
            _session?.Dispose();
            _session = null;
            HelpWindowHost.CloseAll();
            Assert.That(() => HelpWindowHost.OpenCount, Is.EqualTo(0).After(15000).PollEvery(50), "every window closes, also those a test left open");
        }

        // The lines of a text as the document shows them: either line ending, trimmed, and no blank ones.
        private static string[] Lines(string text) =>
            text.Replace("\r\n", "\n").Split('\n').Select(line => line.Trim()).Where(line => line.Length > 0).ToArray();

        private static int PersianLetters(string text) => text.Count(c => c >= '\u0600' && c <= '\u06FF');
    }
}
