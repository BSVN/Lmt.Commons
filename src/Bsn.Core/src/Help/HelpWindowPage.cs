using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Threading.Tasks;
using Microsoft.Maui;
using Microsoft.Maui.Controls;
using Microsoft.Maui.Graphics;

namespace Bsn.Core.Interop.Help
{
    /// <summary>
    /// What the help window shows: a search bar, and the lines of the help,
    /// one label each, laid out by the text of the line. The window stays
    /// left to right; a line that holds a word of a right-to-left script is a
    /// right-to-left label, so it starts at the right and wraps at the
    /// window's width, and every other line (a header in bold, a code line in
    /// a monospace font, a line of text) starts at the left.
    ///
    /// A search tints every line that holds a match, and the line of the
    /// current match more; Next, Previous and Enter move from line to line.
    /// The match itself is not marked inside the line: both backends lay a
    /// plain text out as one label, and a formatted string with spans not as
    /// one (measured on the WPF backend: the spans came out larger than the
    /// text around them and the lines overlapped, with or without a font on
    /// every span).
    /// </summary>
    internal sealed class HelpWindowPage : ContentPage
    {
        // The line of the current match: the khaki of the first window of this
        // module (issue #54). A line with any match: a lighter tint of it.
        private static readonly Color CurrentMatchColor = Color.FromRgb(0xF0, 0xE6, 0x8C);
        private static readonly Color MatchLineColor = Color.FromRgb(0xFA, 0xF4, 0xD2);

        private const double LineFontSize = 14;

        private readonly HelpLine[] _lines;
        private readonly Entry _search = new Entry { Placeholder = "Find", WidthRequest = 220 };
        private readonly Label _matchCount = new Label { VerticalOptions = LayoutOptions.Center };
        private readonly ScrollView _scroll = new ScrollView();
        private readonly VerticalStackLayout _document = new VerticalStackLayout { Padding = new Thickness(20, 12, 20, 12) };

        // One band per line (a Border around the label), and the bands of the
        // lines that hold a match, in the order of the help: the search moves
        // from one to the next.
        private readonly List<Border> _labels = new List<Border>();
        private readonly List<Border> _matchLabels = new List<Border>();
        private int _current = -1;

        public HelpWindowPage(IReadOnlyList<HelpLine> lines, string title)
        {
            _lines = lines as HelpLine[] ?? lines.ToArray();
            Title = title;

            var find = new Label { Text = "Find:", VerticalOptions = LayoutOptions.Center };
            var previous = new Button { Text = "Previous" };
            previous.Clicked += OnPrevious;
            var next = new Button { Text = "Next" };
            next.Clicked += OnNext;
            var bar = new HorizontalStackLayout
            {
                Spacing = 8,
                Padding = new Thickness(10, 8, 10, 6),
                Children = { find, _search, previous, next, _matchCount }
            };
            _search.TextChanged += OnSearchChanged;
            _search.Completed += OnSearchCompleted;
            _scroll.Content = _document;

            var grid = new Grid
            {
                RowDefinitions =
                {
                    new RowDefinition { Height = GridLength.Auto },
                    new RowDefinition { Height = GridLength.Star }
                },
                Children = { bar, _scroll }
            };
            Grid.SetRow(_scroll, 1);
            Content = grid;

            ShowLines();
        }

        /// <summary>The text of the search box. Setting it lays the lines out again.</summary>
        public string Search
        {
            get => _search.Text ?? string.Empty;
            set => _search.Text = value;
        }

        /// <summary>What the window says of the search: "3 match(es)", or nothing without a search.</summary>
        public string MatchCountText => _matchCount.Text ?? string.Empty;

        /// <summary>The number of lines that hold a match of the search, or 0 without a search.</summary>
        public int MatchCount => _matchLabels.Count;

        /// <summary>The text of every line, as it was handed to the window.</summary>
        public string Text => string.Join(Environment.NewLine, _lines.Select(line => line.Text));

        private void OnSearchChanged(object? sender, TextChangedEventArgs e)
        {
            ShowLines();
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

        // Makes every label again and tints the lines that hold a match of
        // the search: the text is what the window was handed, never touched.
        private void ShowLines()
        {
            var search = Search;
            _document.Children.Clear();
            _labels.Clear();
            _matchLabels.Clear();
            _current = -1;
            var matches = 0;

            foreach (var line in _lines)
            {
                var band = MakeLine(line);
                var count = HelpSearch.Count(line.Text, search);
                if (count > 0)
                {
                    matches += count;
                    band.BackgroundColor = MatchLineColor;
                    _matchLabels.Add(band);
                }

                _document.Children.Add(band);
                _labels.Add(band);
            }

            _matchCount.Text = search.Length == 0
                ? string.Empty
                : string.Format(CultureInfo.InvariantCulture, "{0} match(es)", matches);
        }

        // One line: its label inside a border without a stroke. The border is
        // what a search tints - the backends map a background to a Border and
        // not to a Label (measured on the WPF backend: a Label's background
        // is not drawn).
        private static Border MakeLine(HelpLine line)
        {
            var label = new Label
            {
                Text = line.Text,
                // The direction is the line's own: a right-to-left label starts
                // its text at the right, a left-to-right one at the left.
                FlowDirection = line.RightToLeft ? Microsoft.Maui.FlowDirection.RightToLeft : Microsoft.Maui.FlowDirection.LeftToRight,
                HorizontalOptions = LayoutOptions.Fill,
                HorizontalTextAlignment = TextAlignment.Start,
                LineBreakMode = LineBreakMode.WordWrap,
                FontSize = LineFontSize,
                FontAttributes = line.Kind == HelpLineKind.Header ? FontAttributes.Bold : FontAttributes.None,
                FontFamily = line.Kind == HelpLineKind.Code ? HelpWindowPlatform.CodeFontFamily : null
            };

            return new Border
            {
                StrokeThickness = 0,
                Stroke = Colors.Transparent,
                Padding = new Thickness(6, 1, 6, 1),
                Margin = line.Kind switch
                {
                    HelpLineKind.Header => new Thickness(0, 14, 0, 4),
                    HelpLineKind.Code => new Thickness(0),
                    _ => new Thickness(0, 0, 0, 0)
                },
                HorizontalOptions = LayoutOptions.Fill,
                Content = label
            };
        }

        // Moves from line to line: forward with Next and Enter, backward
        // with Previous, around the ends. The line of the current match is
        // tinted more than the others, and scrolled into view.
        private void Move(int step)
        {
            if (_matchLabels.Count == 0)
            {
                return;
            }

            if (_current >= 0)
            {
                _matchLabels[_current].BackgroundColor = MatchLineColor;
            }

            var next = (_current + step) % _matchLabels.Count;
            _current = next < 0 ? next + _matchLabels.Count : next;
            _matchLabels[_current].BackgroundColor = CurrentMatchColor;
            _ = ScrollToAsync(_matchLabels[_current]);
        }

        private async Task ScrollToAsync(VisualElement label)
        {
            try
            {
                await _scroll.ScrollToAsync(label, ScrollToPosition.Start, false);
            }
            catch (Exception ex)
            {
                // Scrolling is all that fails here, and the window stays usable:
                // nothing above depends on it.
                HelpWindowHost.ReportFailure(ex.GetBaseException().Message);
            }
        }
    }
}
