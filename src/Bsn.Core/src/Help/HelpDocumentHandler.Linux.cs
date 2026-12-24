#if BSN_HELP_WINDOW_GTK
// The document of the help window on Linux: a Gtk.TextView whose buffer
// carries tags. The text can be selected and copied; a tag sets the
// direction and the justification of a line, the weight of a header, the
// family of a code line, and the background of a match of the search.

// The platform-compatibility analyzer cannot see that this is the Linux
// backend, called only where HelpWindowPlatform.IsAvailable was true: its
// finding is switched off for the file, as in HelpWindowPlatform.Linux.cs.
#pragma warning disable CA1416

using System;
using System.Collections.Generic;
using Microsoft.Maui;
using Microsoft.Maui.Handlers;

namespace Bsn.Core.Interop.Help
{
    /// <summary>
    /// Makes the rich text of <see cref="HelpDocumentView"/> on the GTK4
    /// backend: a Gtk.TextView with a tag per thing a line is.
    /// </summary>
    internal sealed class HelpDocumentHandler : Microsoft.Maui.Platforms.Linux.Gtk4.Handlers.GtkViewHandler<IHelpDocumentView, Gtk.TextView>
    {
        public static readonly IPropertyMapper<IHelpDocumentView, HelpDocumentHandler> Mapper =
            new PropertyMapper<IHelpDocumentView, HelpDocumentHandler>(ViewHandler.ViewMapper)
            {
                [nameof(IHelpDocumentView.Lines)] = MapDocument,
                [nameof(IHelpDocumentView.Search)] = MapDocument,
                [nameof(IHelpDocumentView.CurrentMatch)] = MapCurrentMatch
            };

        // Pango weighs a bold face at 700.
        private const int BoldWeight = 700;

        // The color behind a match: the khaki of the first window of this
        // module (issue #54).
        private const string MatchColor = "#F0E68C";

        private readonly List<(int Start, int End)> _marks = new List<(int Start, int End)>();

        private Gtk.TextTag? _header;
        private Gtk.TextTag? _code;
        private Gtk.TextTag? _rightToLeft;
        private Gtk.TextTag? _match;

        public HelpDocumentHandler()
            : base(Mapper)
        {
        }

        protected override Gtk.TextView CreatePlatformView()
        {
            // Not editable, and selecting is what it is for: the view does
            // not scroll by itself (the MAUI ScrollView around it does).
            var view = Gtk.TextView.New();
            view.SetEditable(false);
            view.SetCursorVisible(false);
            view.SetWrapMode(Gtk.WrapMode.WordChar);
            view.SetLeftMargin(12);
            view.SetRightMargin(12);
            return view;
        }

        public static void MapDocument(HelpDocumentHandler handler, IHelpDocumentView view)
        {
            handler.BuildDocument();
        }

        public static void MapCurrentMatch(HelpDocumentHandler handler, IHelpDocumentView view)
        {
            handler.BringMatchIntoView(view.CurrentMatch);
        }

        private void BuildDocument()
        {
            if (VirtualView is null || PlatformView is null)
            {
                return;
            }

            var buffer = PlatformView.GetBuffer();
            EnsureTags(buffer);

            buffer.GetBounds(out var start, out var end);
            buffer.Delete(start, end);
            _marks.Clear();

            var search = VirtualView.Search ?? string.Empty;
            foreach (var line in VirtualView.Lines)
            {
                buffer.GetEndIter(out var lineStart);
                var from = lineStart.GetOffset();

                if (search.Length == 0)
                {
                    Insert(buffer, line.Text);
                }
                else
                {
                    // The odd pieces of the split are the matches.
                    var pieces = HelpSearch.Split(line.Text, search);
                    for (var index = 0; index < pieces.Length; index++)
                    {
                        if (pieces[index].Length == 0)
                        {
                            continue;
                        }

                        Insert(buffer, pieces[index], out var pieceStart, out var pieceEnd);
                        if (index % 2 == 1)
                        {
                            _marks.Add((pieceStart, pieceEnd));
                        }
                    }
                }

                buffer.GetEndIter(out var lineEnd);
                var to = lineEnd.GetOffset();
                Insert(buffer, Environment.NewLine);

                // The tags of the line over its text: its direction and
                // justification, and what kind it is (a line of text has
                // no tag of its own).
                if (line.RightToLeft)
                {
                    ApplyTag(buffer, _rightToLeft!, from, to);
                }

                var kind = line.Kind switch
                {
                    HelpLineKind.Header => _header,
                    HelpLineKind.Code => _code,
                    _ => null
                };
                if (kind is not null)
                {
                    ApplyTag(buffer, kind, from, to);
                }
            }

            foreach (var mark in _marks)
            {
                ApplyTag(buffer, _match!, mark.Start, mark.End);
            }

            if (VirtualView is HelpDocumentView view)
            {
                view.ReadMarks = () => _marks.ConvertAll(mark => Text(buffer, mark.Start, mark.End));
                view.SelectAll = () =>
                {
                    buffer.GetBounds(out var first, out var last);
                    buffer.SelectRange(first, last);
                    return buffer.GetText(first, last, true);
                };
            }
        }

        private void BringMatchIntoView(int index)
        {
            if (index < 0 || index >= _marks.Count || PlatformView is null)
            {
                return;
            }

            var buffer = PlatformView.GetBuffer();
            buffer.GetIterAtOffset(out var iter, _marks[index].Start);

            // The line of the match at the top of the view.
            PlatformView.ScrollToIter(iter, 0, true, 0, 0);
        }

        // The tags, once per buffer: a tag belongs to the table of its buffer.
        private void EnsureTags(Gtk.TextBuffer buffer)
        {
            if (_match is not null)
            {
                return;
            }

            _header = Gtk.TextTag.New("bsn-help-header");
            _header.Weight = BoldWeight;
            _header.PixelsAboveLines = 10;

            _code = Gtk.TextTag.New("bsn-help-code");
            _code.Family = HelpWindowPlatform.CodeFontFamily;

            // A right-to-left line starts at the right.
            _rightToLeft = Gtk.TextTag.New("bsn-help-right-to-left");
            _rightToLeft.Direction = Gtk.TextDirection.Rtl;
            _rightToLeft.Justification = Gtk.Justification.Right;

            _match = Gtk.TextTag.New("bsn-help-match");
            _match.Background = MatchColor;

            foreach (var tag in new[] { _header, _code, _rightToLeft, _match })
            {
                buffer.TagTable!.Add(tag);
            }
        }

        private static void Insert(Gtk.TextBuffer buffer, string text)
        {
            buffer.GetEndIter(out var end);
            buffer.Insert(end, text, -1);
        }

        // Inserts at the end of the buffer, and says where it landed: in the
        // offsets of the buffer itself, which count characters.
        private static void Insert(Gtk.TextBuffer buffer, string text, out int start, out int end)
        {
            buffer.GetEndIter(out var before);
            start = before.GetOffset();
            buffer.Insert(before, text, -1);
            buffer.GetEndIter(out var after);
            end = after.GetOffset();
        }

        private static void ApplyTag(Gtk.TextBuffer buffer, Gtk.TextTag tag, int start, int end)
        {
            buffer.GetIterAtOffset(out var first, start);
            buffer.GetIterAtOffset(out var last, end);
            buffer.ApplyTag(tag, first, last);
        }

        private static string Text(Gtk.TextBuffer buffer, int start, int end)
        {
            buffer.GetIterAtOffset(out var first, start);
            buffer.GetIterAtOffset(out var last, end);
            return buffer.GetText(first, last, true);
        }
    }
}
#pragma warning restore CA1416
#endif
