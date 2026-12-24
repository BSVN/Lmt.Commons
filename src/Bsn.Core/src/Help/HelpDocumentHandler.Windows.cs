#if BSN_HELP_WINDOW_WPF
// The document of the help window on Windows: a WPF flow document in a
// FlowDocumentScrollViewer - the control the first window of this module
// had, written in PowerShell then. The text can be selected and copied; a
// paragraph has a direction of its own; a run can carry a background, which
// is how a search marks exactly its matches.

using System;
using System.Collections.Generic;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Documents;
using System.Windows.Media;
using Microsoft.Maui;
using Microsoft.Maui.Handlers;
// WPF and MAUI both have a Thickness and a FlowDirection: these are WPF's.
using WThickness = System.Windows.Thickness;
using WFlowDirection = System.Windows.FlowDirection;

namespace Bsn.Core.Interop.Help
{
    /// <summary>
    /// Makes the rich text of <see cref="HelpDocumentView"/> on the WPF
    /// backend: a flow document, one paragraph per line, laid out by the text
    /// of the line, with the matches of the search marked in the text.
    /// </summary>
    internal sealed class HelpDocumentHandler : Microsoft.Maui.Handlers.WPFViewHandler<IHelpDocumentView, FlowDocumentScrollViewer>
    {
        public static readonly IPropertyMapper<IHelpDocumentView, HelpDocumentHandler> Mapper =
            new PropertyMapper<IHelpDocumentView, HelpDocumentHandler>(ViewHandler.ViewMapper)
            {
                [nameof(IHelpDocumentView.Lines)] = MapDocument,
                [nameof(IHelpDocumentView.Search)] = MapDocument,
                [nameof(IHelpDocumentView.CurrentMatch)] = MapCurrentMatch
            };

        // The color behind a match: the khaki of the first window of this
        // module (issue #54).
        private static readonly SolidColorBrush MatchBrush = new SolidColorBrush(Color.FromRgb(0xF0, 0xE6, 0x8C));

        private const double LineFontSize = 14;

        // One run per match of the search, in the order of the help: the
        // search brings one of them into view.
        private readonly List<Run> _marks = new List<Run>();

        public HelpDocumentHandler()
            : base(Mapper)
        {
        }

        protected override FlowDocumentScrollViewer CreatePlatformView()
        {
            // Selecting is what it is for (the viewer never edits). It does
            // not scroll by itself: the MAUI ScrollView around it does, once,
            // for the whole document.
            return new FlowDocumentScrollViewer
            {
                IsToolBarVisible = false,
                VerticalScrollBarVisibility = System.Windows.Controls.ScrollBarVisibility.Disabled,
                Margin = new WThickness(10, 0, 10, 10)
            };
        }

        public static void MapDocument(HelpDocumentHandler handler, IHelpDocumentView view)
        {
            handler.BuildDocument();
        }

        public static void MapCurrentMatch(HelpDocumentHandler handler, IHelpDocumentView view)
        {
            handler.BringMatchIntoView(view.CurrentMatch);
        }

        // The document, made again for every change of the lines or of the
        // search. The help is not reworded: every line is a paragraph.
        private void BuildDocument()
        {
            if (VirtualView is null || PlatformView is null)
            {
                return;
            }

            // What the tests read through UI Automation.
            AutomationProperties.SetAutomationId(PlatformView, "HelpDocument");

            var search = VirtualView.Search ?? string.Empty;
            _marks.Clear();
            var document = new FlowDocument
            {
                PagePadding = new WThickness(20, 12, 20, 12),
                FontFamily = new FontFamily("Segoe UI"),
                FontSize = LineFontSize
            };

            foreach (var line in VirtualView.Lines)
            {
                document.Blocks.Add(MakeParagraph(line, search));
            }

            PlatformView.Document = document;

            if (VirtualView is HelpDocumentView view)
            {
                var viewer = PlatformView;
                view.ReadMarks = () => _marks.ConvertAll(run => run.Text);
                view.SelectAll = () =>
                {
                    viewer.Selection.Select(viewer.Document.ContentStart, viewer.Document.ContentEnd);
                    return viewer.Selection.Text;
                };
            }
        }

        private Paragraph MakeParagraph(HelpLine line, string search)
        {
            // A line that reads right to left is a right-to-left paragraph:
            // it starts at the right and wraps at the window's width.
            var paragraph = new Paragraph
            {
                FlowDirection = line.RightToLeft ? WFlowDirection.RightToLeft : WFlowDirection.LeftToRight
            };
            switch (line.Kind)
            {
                case HelpLineKind.Header:
                    paragraph.FontWeight = System.Windows.FontWeights.Bold;
                    paragraph.Margin = new WThickness(0, 14, 0, 4);
                    break;
                case HelpLineKind.Code:
                    paragraph.FontFamily = new FontFamily(HelpWindowPlatform.CodeFontFamily);
                    paragraph.Margin = new WThickness(0);
                    break;
                default:
                    paragraph.Margin = new WThickness(0, 1, 0, 1);
                    break;
            }

            if (search.Length == 0)
            {
                // An empty pattern would split the text into single characters.
                paragraph.Inlines.Add(new Run(line.Text));
                return paragraph;
            }

            // The odd pieces of the split are the matches.
            var pieces = HelpSearch.Split(line.Text, search);
            for (var index = 0; index < pieces.Length; index++)
            {
                if (pieces[index].Length == 0)
                {
                    continue;
                }

                var run = new Run(pieces[index]);
                if (index % 2 == 1)
                {
                    run.Background = MatchBrush;
                    _marks.Add(run);
                }

                paragraph.Inlines.Add(run);
            }

            return paragraph;
        }

        private void BringMatchIntoView(int index)
        {
            if (index < 0 || index >= _marks.Count || PlatformView is null)
            {
                return;
            }

            _marks[index].BringIntoView();
        }
    }
}
#endif
