using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using Microsoft.Maui;
using Microsoft.Maui.Controls;

namespace Bsn.Core.Interop.Help
{
    /// <summary>
    /// What the help window shows: a search bar, and the lines of the help
    /// as a document. The layout is in HelpWindowPage.xaml; this is what it
    /// does. The window stays left to right; a line that holds a word of a
    /// right-to-left script starts at the right and wraps at the window's
    /// width, and every other line (a header in bold, a code line in a
    /// monospace font, a line of text) starts at the left. The text can be
    /// selected and copied.
    ///
    /// A search marks its matches in the text, and Next, Previous and Enter
    /// bring one match after the other into view. The document is a
    /// <see cref="HelpDocumentView"/>, a custom view: MAUI has no text that
    /// can be selected, and the backends mark nothing inside a line.
    /// </summary>
    public sealed partial class HelpWindowPage : ContentPage
    {
        private readonly HelpLine[] _lines;
        private int _current = -1;

        public HelpWindowPage(IReadOnlyList<HelpLine> lines, string title)
        {
            _lines = lines as HelpLine[] ?? lines.ToArray();
            Title = title;
            InitializeComponent();
            Document.Lines = _lines;
            ShowSearch();
        }

        /// <summary>The text of the search box. Setting it lays the lines out again.</summary>
        public string Search
        {
            get => SearchBox.Text ?? string.Empty;
            set => SearchBox.Text = value;
        }

        /// <summary>What the window says of the search: "3 match(es)", or nothing without a search.</summary>
        public string MatchCountText => MatchCountLabel.Text ?? string.Empty;

        /// <summary>The number of matches of the search, or 0 without a search.</summary>
        public int MatchCount => HelpDocumentView.CountMatches(_lines, Search);

        /// <summary>The match the search is on: -1 while none is chosen (no search, or none moved to yet), else its number among the matches.</summary>
        public int CurrentMatch => _current;

        /// <summary>The search box as the platform has it: for platform code that must know whether the keyboard is in it.</summary>
        internal object? SearchBoxPlatform => SearchBox.Handler?.PlatformView;

        /// <summary>The text of every line, as it was handed to the window.</summary>
        public string Text => string.Join(Environment.NewLine, _lines.Select(line => line.Text));

        /// <summary>The texts the search marks in the document, in the order of the help.</summary>
        public IReadOnlyList<string> Marks => Document.ReadMarks?.Invoke() ?? Array.Empty<string>();

        /// <summary>Everything the document holds, selected at once: the text can be selected.</summary>
        public string SelectAllText() => Document.SelectAll?.Invoke() ?? string.Empty;

        /// <summary>
        /// What Enter in the search box does: Next. The path of the
        /// Completed event, for a platform whose backend raises none for
        /// an entry (the GTK4 backend raises none: measured, the entry's
        /// own activate, which a Return key emits, moved nothing).
        /// </summary>
        internal void SearchCompleted() => Move(1);

        // The handlers the page's XAML names.
        private void OnSearchChanged(object? sender, TextChangedEventArgs e)
        {
            ShowSearch();
        }

        private void OnSearchCompleted(object? sender, EventArgs e)
        {
            Move(1);
        }

        private void OnPrevious(object? sender, EventArgs e)
        {
            Move(-1);
        }

        private void OnNext(object? sender, EventArgs e)
        {
            Move(1);
        }

        // Hands the search to the document, which marks its matches in the
        // text: the lines are what the window was handed, never touched.
        private void ShowSearch()
        {
            var search = Search;
            _current = -1;
            Document.CurrentMatch = -1;
            Document.Search = search;
            MatchCountLabel.Text = search.Length == 0
                ? string.Empty
                : string.Format(CultureInfo.InvariantCulture, "{0} match(es)", MatchCount);
        }

        // Moves from match to match: forward with Next and Enter, backward
        // with Previous, around the ends.
        private void Move(int step)
        {
            var count = MatchCount;
            if (count == 0)
            {
                return;
            }

            var next = (_current + step) % count;
            _current = next < 0 ? next + count : next;
            Document.CurrentMatch = _current;
        }
    }
}
