using Bsn.Core.Interop.Help;
using NUnit.Framework;

namespace Bsn.Core.Tests
{
    /// <summary>
    /// Unit tests for HelpSearch: how the help window finds the matches of a
    /// search in a line, ignoring case and taking the search literally.
    /// </summary>
    [TestFixture]
    public class HelpSearchTests
    {
        [Test]
        public void Split_SplitsAroundTheMatches_IgnoringCase()
        {
            Assert.That(HelpSearch.Split("Get-Culture and GET-CULTURE", "culture"),
                Is.EqualTo(new[] { "Get-", "Culture", " and GET-", "CULTURE", "" }));
        }

        [Test]
        public void Split_OfAMissingSearch_IsTheTextItself()
        {
            Assert.That(HelpSearch.Split("nothing here", "elsewhere"), Is.EqualTo(new[] { "nothing here" }));
        }

        [Test]
        public void Split_TakesTheSearchLiterally()
        {
            // A dot is a dot, not "any character"; brackets and stars are
            // theirs.
            Assert.That(HelpSearch.Split("a.b axb", "a.b"), Is.EqualTo(new[] { "", "a.b", " axb" }));
            Assert.That(HelpSearch.Split("x [string[]] y", "[string[]]"), Is.EqualTo(new[] { "x ", "[string[]]", " y" }));
        }

        [Test]
        public void Split_OfAnEmptySearch_DoesNotSplitAtAll()
        {
            // An empty pattern would split the text into single characters.
            Assert.That(HelpSearch.Split("abc", string.Empty), Is.EqualTo(new[] { "abc" }));
            Assert.That(HelpSearch.Split("abc", null), Is.EqualTo(new[] { "abc" }));
        }

        [Test]
        public void Count_CountsTheMatches_OfACompleteLine()
        {
            Assert.That(HelpSearch.Count("Get-BsnHelp -UICulture", "help"), Is.EqualTo(1));
            Assert.That(HelpSearch.Count("Get-Help, Get-BsnHelp and help", "help"), Is.EqualTo(3));
            Assert.That(HelpSearch.Count("Get-Command", "help"), Is.EqualTo(0));
            Assert.That(HelpSearch.Count("anything", string.Empty), Is.EqualTo(0));
        }
    }
}
