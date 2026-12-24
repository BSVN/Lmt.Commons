using System.Linq;
using Bsn.Core.Interop.Help;
using NUnit.Framework;

namespace Bsn.Core.Tests
{
    /// <summary>
    /// Unit tests for HelpText: what the help window decides about text -
    /// which script a help reads in, what kind each of its lines is, and
    /// how the complete help is cut into the lines of the window. The rules
    /// came with issue #54 from the window that was written in PowerShell;
    /// the Persian letters are written as their code points, so that this
    /// file is ASCII like every script of the repository.
    /// </summary>
    [TestFixture]
    public class HelpTextTests
    {
        // "This is a Persian line": six words of the Arabic block.
        private const string PersianLine = "\u0627\u06CC\u0646 \u06CC\u06A9 \u062E\u0637 \u0641\u0627\u0631\u0633\u06CC \u0627\u0633\u062A";
        private const string PersianWord = "\u062E\u0637";
        private const string SecondPersianWord = "\u062F\u06CC\u06AF\u0631";
        private const string EnglishLine = "Shows PowerShell help in a chosen UI culture (language).";

        // === which way a text reads ===

        [Test]
        public void ReadsRightToLeft_WhenRightToLeftWordsOutnumberLatinWords()
        {
            Assert.That(HelpText.ReadsRightToLeft(PersianLine), Is.True);
            Assert.That(HelpText.ReadsRightToLeft(PersianWord + " " + SecondPersianWord + " Get"), Is.True, "two Persian words against one Latin word");
            Assert.That(HelpText.ReadsRightToLeft(PersianWord + " Get-Command"), Is.False, "one Persian word against two Latin words in one identifier");
            Assert.That(HelpText.ReadsRightToLeft(EnglishLine), Is.False);
            Assert.That(HelpText.ReadsRightToLeft("Urdu written in Latin letters reads left to right."), Is.False, "Latin letters are Latin words, whatever the language");
        }

        [Test]
        public void ReadsRightToLeft_ByWordsNotByLetters()
        {
            // Persian prose about commands names many identifiers, and one
            // identifier carries many letters. The prose of Suspend-Computer
            // in fa-IR holds 315 Persian letters against 268 Latin ones, but
            // 81 Persian words against 37 (measured, see Test-BsnHelpTextRightToLeft).
            var longIdentifier = new string('x', 60);
            Assert.That(HelpText.ReadsRightToLeft(PersianWord + " " + SecondPersianWord + " " + longIdentifier), Is.True, "two words of four letters against one word of sixty");
            var longPersianWord = new string('\u0627', 60);
            Assert.That(HelpText.ReadsRightToLeft(longPersianWord + " Get Command"), Is.False, "one word of sixty letters against two words of four");
        }

        [Test]
        public void ReadsRightToLeft_OfNothingIsFalse()
        {
            Assert.That(HelpText.ReadsRightToLeft(null), Is.False);
            Assert.That(HelpText.ReadsRightToLeft(string.Empty), Is.False);
            Assert.That(HelpText.ReadsRightToLeft("   "), Is.False);
            Assert.That(HelpText.ReadsRightToLeft("12345 (!)"), Is.False, "digits and punctuation are no word of any script");
        }

        [Test]
        public void HasRightToLeftWord_WithOneWordOfSuchAScript()
        {
            Assert.That(HelpText.HasRightToLeftWord(PersianWord + " under its Persian description"), Is.True);
            Assert.That(HelpText.HasRightToLeftWord("    Required?                    false"), Is.False);
            Assert.That(HelpText.HasRightToLeftWord("\u05D0 \u05D1 \u05D2"), Is.True, "the Hebrew block reads right to left as well");
            Assert.That(HelpText.HasRightToLeftWord(null), Is.False);
        }

        // === the kind of a line ===

        [Test]
        public void KindOf_TellsAHeaderByItsLackOfIndentation()
        {
            Assert.That(HelpText.KindOf("NAME"), Is.EqualTo(HelpLineKind.Header));
            Assert.That(HelpText.KindOf("PARAMETERS"), Is.EqualTo(HelpLineKind.Header));
            Assert.That(HelpText.KindOf("\u0646\u0627\u0645"), Is.EqualTo(HelpLineKind.Header), "a title of an about topic, in its own language");
            Assert.That(HelpText.KindOf("    Get-BsnHelp"), Is.EqualTo(HelpLineKind.Text));
            Assert.That(HelpText.KindOf("\t-Detailed"), Is.EqualTo(HelpLineKind.Text));
        }

        [Test]
        public void KindOf_TakesTheMetadataOfAParameterAsCode()
        {
            foreach (var line in new[]
                     {
                         "    Required?                    false",
                         "    Position?                    named",
                         "    Default value               None",
                         "    Accept pipeline input?      True (ByValue)",
                         "    Aliases                     none",
                         "    Accept wildcard characters? false"
                     })
            {
                Assert.That(HelpText.KindOf(line), Is.EqualTo(HelpLineKind.Code), line);
            }

            // Prose that begins with one of the two names without a question
            // mark is text: the metadata line has columns.
            Assert.That(HelpText.KindOf("    Aliases are listed below."), Is.EqualTo(HelpLineKind.Text));
            Assert.That(HelpText.KindOf("    Default value is 10 here."), Is.EqualTo(HelpLineKind.Text));
        }

        [Test]
        public void KindOf_TakesThePromptOfAnExampleAsCode_OnBothEditions()
        {
            // The prompt of an example is "PS > command" on PowerShell 7 and
            // "PS C:\>command" on Windows PowerShell 5.1: no space may follow
            // the ">" (measured).
            Assert.That(HelpText.KindOf("    PS > Get-Command"), Is.EqualTo(HelpLineKind.Code));
            Assert.That(HelpText.KindOf("    PS C:\\>Get-Command"), Is.EqualTo(HelpLineKind.Code));
            Assert.That(HelpText.KindOf("    PS /home/user> Get-Command"), Is.EqualTo(HelpLineKind.Code));
            Assert.That(HelpText.KindOf("    PSUnknown is a name"), Is.EqualTo(HelpLineKind.Text));
            Assert.That(HelpText.KindOf("    Required: it is not a question"), Is.EqualTo(HelpLineKind.Text));
        }

        // === the lines of the window ===

        [Test]
        public void Split_JoinsTheLinesOfOnePersianParagraph()
        {
            // The about topics of the repository are wrapped at eighty
            // columns in their files: joined, the window wraps a paragraph
            // as a paragraph.
            var lines = HelpText.Split("DESCRIPTION\n    " + PersianWord + " " + SecondPersianWord + "\n    " + PersianWord + "\n\nPARAMETERS");

            Assert.That(lines.Select(line => line.Kind), Is.EqualTo(new[] { HelpLineKind.Header, HelpLineKind.Text, HelpLineKind.Header }));
            Assert.That(lines[1].Text, Is.EqualTo(PersianWord + " " + SecondPersianWord + " " + PersianWord), "joined with single spaces, and trimmed: the window wraps it as one paragraph");
            Assert.That(lines[1].RightToLeft, Is.True);
        }

        [Test]
        public void Split_KeepsALatinOnlyLineOfItsOwn_InsidePersianProse()
        {
            // A URL in the middle of Persian prose is not a right-to-left line.
            var lines = HelpText.Split("    " + PersianWord + "\n    https://example.org/help\n    " + SecondPersianWord);

            Assert.That(lines.Count, Is.EqualTo(3));
            Assert.That(lines.Select(line => line.RightToLeft), Is.EqualTo(new[] { true, false, true }));
            Assert.That(lines[1].Text, Is.EqualTo("    https://example.org/help"));
            Assert.That(lines[0].Text, Is.EqualTo(PersianWord), "the line before the URL is a paragraph of its own, without the one after");
        }

        [Test]
        public void Split_LaysAHeaderOutByItsOwnText_AndKeepsTheRestApart()
        {
            var lines = HelpText.Split("\u0646\u0627\u0645\n    Get-Command\n    Required?                    false\n    " + PersianWord + "  ");

            Assert.That(lines.Select(line => line.Kind), Is.EqualTo(new[] { HelpLineKind.Header, HelpLineKind.Text, HelpLineKind.Code, HelpLineKind.Text }));
            Assert.That(lines.Select(line => line.RightToLeft), Is.EqualTo(new[] { true, false, false, true }));
            Assert.That(lines[1].Text, Is.EqualTo("    Get-Command"), "a left-to-right line keeps its indentation: it is how the console shows it");
            Assert.That(lines[3].Text, Is.EqualTo(PersianWord), "a right-to-left text line is a paragraph: trimmed, and without its trailing whitespace");
        }

        [Test]
        public void Split_NeverAnswersABlankLine()
        {
            var lines = HelpText.Split("NAME   \r\n\r\n  \r\n    Get-Command\t\r\n");

            Assert.That(lines.Count, Is.EqualTo(2));
            Assert.That(lines[0].Text, Is.EqualTo("NAME"));
            Assert.That(lines[1].Text, Is.EqualTo("    Get-Command"), "leading whitespace is kept: it is how the console shows the line");
        }

        [Test]
        public void Split_OfNothingIsNothing()
        {
            Assert.That(HelpText.Split(null), Is.Empty);
            Assert.That(HelpText.Split(string.Empty), Is.Empty);
            Assert.That(HelpText.Split("\n\n  \n"), Is.Empty);
        }
    }
}
