using System;
using System.Collections.Generic;
using Microsoft.Maui;
using Microsoft.Maui.Controls;

namespace Bsn.Core.Interop.Help
{
    /// <summary>
    /// The document of the help window as MAUI sees it: the lines, the
    /// search whose matches are marked in the text, and the match to bring
    /// into view.
    /// </summary>
    public interface IHelpDocumentView : IView
    {
        IReadOnlyList<HelpLine> Lines { get; }

        /// <summary>The search whose matches are marked in the text; empty for none.</summary>
        string Search { get; }

        /// <summary>The match to bring into view, counted over all lines; -1 for none.</summary>
        int CurrentMatch { get; }
    }

    /// <summary>
    /// The document of the help window. It is a custom view with a handler
    /// per platform (HelpDocumentHandler), because what the window needs is
    /// rich text that can be selected, and neither MAUI nor its two desktop
    /// backends of dotnet/maui-labs have one: a Label is a TextBlock or a
    /// Gtk.Label, which selects nothing; a Label with a FormattedText is not
    /// laid out as one text on the WPF backend (measured). So each platform
    /// makes the rich text with what it has - a WPF flow document on
    /// Windows, a Gtk.TextView with tags on Linux - and this view carries
    /// what both need to know.
    /// </summary>
    public sealed class HelpDocumentView : View, IHelpDocumentView
    {
        public static readonly BindableProperty LinesProperty = BindableProperty.Create(
            nameof(Lines), typeof(IReadOnlyList<HelpLine>), typeof(HelpDocumentView), Array.Empty<HelpLine>());

        public static readonly BindableProperty SearchProperty = BindableProperty.Create(
            nameof(Search), typeof(string), typeof(HelpDocumentView), string.Empty);

        public static readonly BindableProperty CurrentMatchProperty = BindableProperty.Create(
            nameof(CurrentMatch), typeof(int), typeof(HelpDocumentView), -1);

        // Set by the handler: what the native document answers, for the
        // tests. The texts the search marked, and everything selected at
        // once - which proves that the text can be selected at all.
        internal Func<IReadOnlyList<string>>? ReadMarks { get; set; }

        internal Func<string>? SelectAll { get; set; }

        public IReadOnlyList<HelpLine> Lines
        {
            get => (IReadOnlyList<HelpLine>)GetValue(LinesProperty);
            set => SetValue(LinesProperty, value);
        }

        public string Search
        {
            get => (string)GetValue(SearchProperty);
            set => SetValue(SearchProperty, value);
        }

        public int CurrentMatch
        {
            get => (int)GetValue(CurrentMatchProperty);
            set => SetValue(CurrentMatchProperty, value);
        }

        /// <summary>The number of matches of a search in the lines of a document, over all lines.</summary>
        public static int CountMatches(IReadOnlyList<HelpLine> lines, string search)
        {
            var count = 0;
            foreach (var line in lines)
            {
                count += HelpSearch.Count(line.Text, search);
            }

            return count;
        }
    }
}
