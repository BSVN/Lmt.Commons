using System;
using System.Collections.Generic;
using System.Text;
using System.Text.RegularExpressions;

namespace Bsn.Core.Interop.Help
{
    /// <summary>
    /// The three shapes a line of help has in the window of Get-BsnHelp.
    /// </summary>
    public enum HelpLineKind
    {
        /// <summary>A line that is not indented: a section title (NAME, SYNOPSIS, ...).</summary>
        Header,

        /// <summary>The metadata of a parameter, or the prompt line of an example.</summary>
        Code,

        /// <summary>Everything else.</summary>
        Text
    }

    /// <summary>
    /// One line of help as the window shows it.
    /// </summary>
    public sealed class HelpLine
    {
        internal HelpLine(HelpLineKind kind, bool rightToLeft, string text)
        {
            Kind = kind;
            RightToLeft = rightToLeft;
            Text = text;
        }

        public HelpLineKind Kind { get; }

        /// <summary>The line holds a word of a right-to-left script, so the window lays it out right to left.</summary>
        public bool RightToLeft { get; }

        public string Text { get; }
    }

    /// <summary>
    /// What the window decides about text: which script it reads in, and
    /// what kind each of its lines is.
    /// </summary>
    public static class HelpText
    {
        // Every pattern of the window has a match timeout, as the analyzer of
        // the C# asks (S6444): the guard against a pattern that backtracks on
        // a long text. None of these can - they are character classes and
        // literals - and no help is long enough to come near it. (Declared
        // first: the static fields take their values in the order of the
        // file, and a Regex refuses a timeout of zero.)
        internal static readonly TimeSpan MatchTimeout = TimeSpan.FromSeconds(2);

        // The Hebrew and the Arabic block: Arabic, Persian and Urdu letters,
        // with the punctuation and digits that go with them.
        private static readonly Regex RightToLeftWords = new Regex("[\u0590-\u05FF\u0600-\u06FF]+", RegexOptions.Compiled, MatchTimeout);

        private static readonly Regex LatinWords = new Regex("[A-Za-z]+", RegexOptions.Compiled, MatchTimeout);

        // The metadata of a parameter (Required? Position? ... "Default
        // value" and "Aliases" carry no question mark: the pattern of the
        // first window demanded one of every line, so those two were set as
        // text), and the prompt of an example: "PS > command" on PowerShell
        // 7 and "PS C:\>command" on Windows PowerShell 5.1, with no space
        // after the ">" (measured on both editions).
        private static readonly Regex CodeLine = new Regex(
            "^(?:(?:Required|Position|Accept pipeline input|Accept wildcard characters)\\?\\s|(?:Default value|Aliases)\\s\\s)|^PS(?:\\s[^>]*)?>",
            RegexOptions.Compiled, MatchTimeout);

        private static readonly Regex LineBreak = new Regex("\r?\n", RegexOptions.Compiled, MatchTimeout);

        /// <summary>
        /// Whether a text reads right to left: help in Arabic script or in
        /// Hebrew does. Words are counted, not letters: Persian prose about
        /// commands names many identifiers, and one identifier carries many
        /// letters (the prose of Suspend-Computer in fa-IR holds 315 Persian
        /// letters against 268 Latin ones, but 81 Persian words against 37).
        /// A text reads right to left when it holds more words of such a
        /// script than Latin words.
        /// </summary>
        public static bool ReadsRightToLeft(string? text)
        {
            var rightToLeft = Count(RightToLeftWords, text);
            return rightToLeft > 0 && rightToLeft > Count(LatinWords, text);
        }

        /// <summary>
        /// Whether a line holds one word of a right-to-left script: one such
        /// word makes it a right-to-left line in the window.
        /// </summary>
        public static bool HasRightToLeftWord(string? text)
        {
            return Count(RightToLeftWords, text) > 0;
        }

        /// <summary>The kind of one line of rendered help.</summary>
        public static HelpLineKind KindOf(string line)
        {
            if (line.Length == 0 || !char.IsWhiteSpace(line[0]))
            {
                return HelpLineKind.Header;
            }

            var trimmed = line.TrimStart();
            return CodeLine.IsMatch(trimmed) ? HelpLineKind.Code : HelpLineKind.Text;
        }

        /// <summary>
        /// Cuts the complete help, as the console shows it, into the lines of
        /// the window. Consecutive right-to-left lines of kind Text are
        /// joined into one line with single spaces: the about topics of the
        /// repository are wrapped at eighty columns in their files, and
        /// joined, the window wraps a paragraph as a paragraph. A blank
        /// line, a header, a code line or a line without such a word ends a
        /// joined line.
        /// </summary>
        public static List<HelpLine> Split(string? text)
        {
            var rows = new List<HelpLine>();
            if (string.IsNullOrEmpty(text))
            {
                return rows;
            }

            var paragraph = new StringBuilder();
            foreach (var line in LineBreak.Split(text))
            {
                if (string.IsNullOrWhiteSpace(line))
                {
                    Flush(rows, paragraph);
                    continue;
                }

                var kind = KindOf(line);
                var rightToLeft = HasRightToLeftWord(line);
                if (kind == HelpLineKind.Text && rightToLeft)
                {
                    paragraph.Append(line.Trim()).Append(' ');
                    continue;
                }

                Flush(rows, paragraph);
                rows.Add(new HelpLine(kind, rightToLeft, line.TrimEnd()));
            }

            Flush(rows, paragraph);
            return rows;
        }

        private static int Count(Regex regex, string? text)
        {
            return string.IsNullOrEmpty(text) ? 0 : regex.Matches(text).Count;
        }

        private static void Flush(List<HelpLine> rows, StringBuilder paragraph)
        {
            if (paragraph.Length > 0)
            {
                rows.Add(new HelpLine(HelpLineKind.Text, true, paragraph.ToString().TrimEnd()));
                paragraph.Clear();
            }
        }
    }

    /// <summary>
    /// The search of the window: where a text holds a search, and how often.
    /// </summary>
    public static class HelpSearch
    {
        /// <summary>
        /// Splits a line around the matches of a search, ignoring case: the
        /// even pieces are the text, the odd ones the matches.
        /// </summary>
        public static string[] Split(string text, string search)
        {
            if (string.IsNullOrEmpty(search))
            {
                // An empty pattern would split the text into single characters.
                return new[] { text };
            }

            return Regex.Split(text, "(" + Regex.Escape(search) + ")", RegexOptions.IgnoreCase, HelpText.MatchTimeout);
        }

        /// <summary>The number of matches of a search in a line, ignoring case.</summary>
        public static int Count(string text, string search)
        {
            if (string.IsNullOrEmpty(search))
            {
                return 0;
            }

            // The odd pieces of the split are the matches.
            var pieces = Split(text, search);
            var count = 0;
            for (var index = 1; index < pieces.Length; index += 2)
            {
                if (pieces[index].Length > 0)
                {
                    count++;
                }
            }

            return count;
        }
    }
}
