using System;
using System.Threading;
using Bsn.Core.Interop.Help;
using NUnit.Framework;

namespace Bsn.Core.Tests
{
    /// <summary>
    /// Tests for HelpWindowHost, what Bsn.Core calls for the help window.
    /// The text questions run everywhere. The window itself is opened for
    /// real where the platform can show it: on Windows always, on Linux with
    /// GTK 4 and a display; where it cannot, the test says so and is
    /// inconclusive (CI gives the Linux runners GTK 4 and a virtual display).
    /// </summary>
    [TestFixture]
    public class HelpWindowHostTests
    {
        private const string PersianLine = "\u0627\u06CC\u0646 \u06CC\u06A9 \u062E\u0637 \u0641\u0627\u0631\u0633\u06CC \u0627\u0633\u062A";

        private const string Help =
            "NAME\n" +
            "    Get-BsnTest\n" +
            "\n" +
            "SYNOPSIS\n" +
            "    " + PersianLine + "\n" +
            "    Shows test help.\n" +
            "\n" +
            "    Required?                    false\n";

        [Test]
        public void ReadsRightToLeft_IsTheQuestionAboutAHelpAsAWhole()
        {
            Assert.That(HelpWindowHost.ReadsRightToLeft(PersianLine), Is.True);
            Assert.That(HelpWindowHost.ReadsRightToLeft("Shows PowerShell help in a chosen language."), Is.False);
            Assert.That(HelpWindowHost.ReadsRightToLeft(null), Is.False);
        }

        [Test]
        public void Available_AndItsReason_AreOneAnswer()
        {
            if (HelpWindowHost.IsAvailable)
            {
                Assert.That(HelpWindowHost.UnavailableReason, Is.Empty);
            }
            else
            {
                Assert.That(HelpWindowHost.UnavailableReason, Is.Not.Empty, "why the window cannot be shown is said");
                Assert.That(HelpWindowHost.Failure, Is.Null, "nothing was tried yet");
            }
        }

        [Test]
        public void Show_WhereThePlatformCannot_AnswersFalseWithTheReason_AndStartsNothing()
        {
            Assume.That(HelpWindowHost.IsAvailable, Is.False, "the platform can show the window: this is the other case");

            Assert.That(HelpWindowHost.Show(Help, "Test Help"), Is.False);
            Assert.That(HelpWindowHost.Failure, Is.EqualTo(HelpWindowHost.UnavailableReason));
            Assert.That(HelpWindowHost.OpenCount, Is.EqualTo(0));
        }

        [Test]
        public void Show_OpensAWindowWithTheLines_SearchesInIt_OpensAnother_AndCloseAllClosesBoth()
        {
            Assume.That(HelpWindowHost.IsAvailable, Is.True, "the help window cannot be shown here: " + HelpWindowHost.UnavailableReason);
            var before = HelpWindowHost.OpenCount;

            var shown = HelpWindowHost.Show(Help, "First Help");
            Assert.That(shown, Is.True, () => "the window was not shown: " + HelpWindowHost.Failure);
            Assert.That(HelpWindowHost.Failure, Is.Null);
            Assert.That(HelpWindowHost.OpenCount, Is.EqualTo(before + 1));
            Assert.That(HelpWindowHost.IsOnScreen(), Is.True, "the window is mapped on the platform");

            // The complete help, as it was handed over, cut into its lines:
            // the blank lines are no lines of the window. (Split on either
            // line ending: the host joins with the one of the system.)
            var lines = HelpWindowHost.GetText().Split(new[] { "\r\n", "\n" }, StringSplitOptions.None);
            Assert.That(lines, Is.EqualTo(new[]
            {
                "NAME", "    Get-BsnTest", "SYNOPSIS", PersianLine, "    Shows test help.", "    Required?                    false"
            }), "a right-to-left text line is a paragraph of the window: joined and trimmed");

            Assert.That(HelpWindowHost.Search("help"), Does.Match(@"^\d+ match\(es\)$"));
            Assert.That(int.Parse(HelpWindowHost.Search("help").Split(' ')[0]), Is.EqualTo(1));
            Assert.That(HelpWindowHost.Search("nothing-of-this"), Is.EqualTo("0 match(es)"));
            Assert.That(HelpWindowHost.Search(string.Empty), Is.Empty, "without a search the window says nothing");

            // The search marks exactly its matches in the text - the
            // occurrences as they are written - and nothing else.
            Assert.That(HelpWindowHost.GetMarks(), Is.Empty);
            Assert.That(HelpWindowHost.Search("test"), Is.EqualTo("2 match(es)"));
            Assert.That(HelpWindowHost.GetMarks(), Is.EqualTo(new[] { "Test", "test" }), "the 'Test' of Get-BsnTest and the 'test' of the description");
            Assert.That(HelpWindowHost.Search("help"), Is.EqualTo("1 match(es)"));
            Assert.That(HelpWindowHost.GetMarks(), Is.EqualTo(new[] { "help" }));

            // The text can be selected: everything selected at once is the
            // text of the help, paragraph by paragraph.
            var selected = HelpWindowHost.SelectAllText().Replace("\r\n", "\n").TrimEnd('\n');
            Assert.That(selected.Split('\n'),
                Is.EqualTo(new[] { "NAME", "    Get-BsnTest", "SYNOPSIS", PersianLine, "    Shows test help.", "    Required?                    false" }),
                "selected at once, with the search of help still marking its match");

            Assert.That(HelpWindowHost.Show("second window", "Second Help"), Is.True, () => HelpWindowHost.Failure ?? string.Empty);
            Assert.That(HelpWindowHost.OpenCount, Is.EqualTo(before + 2));

            HelpWindowHost.CloseAll();
            Assert.That(() => HelpWindowHost.OpenCount, Is.EqualTo(before).After(10000).PollEvery(50), "closing goes through the thread of the application");
        }
    }
}
