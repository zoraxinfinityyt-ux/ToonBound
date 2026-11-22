import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../core/routes.dart';
import '../core/theme/tokens.dart';

/// Lightweight post formatting. Supported markup:
///   **bold**   *italic* or _italic_   ||spoiler||   @username
/// Everything else is plain text — no HTML, no links that could be spoofed.
class RichPostText extends StatefulWidget {
  const RichPostText(this.text, {super.key, this.style, this.maxLines});
  final String text;
  final TextStyle? style;
  final int? maxLines;

  @override
  State<RichPostText> createState() => _RichPostTextState();
}

class _RichPostTextState extends State<RichPostText> {
  final _revealed = <int>{};
  final _recognizers = <TapGestureRecognizer>[];

  static final _token = RegExp(r'\*\*(.+?)\*\*|\|\|(.+?)\|\||(?<![\w*])\*(?!\s)(.+?)(?<!\s)\*(?!\w)|(?<!\w)_(?!\s)(.+?)(?<!\s)_(?!\w)|@([A-Za-z0-9_]{3,20})', dotAll: true);

  @override
  void dispose() {
    for (final r in _recognizers) {
      r.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
    final c = context.mv;
    final base = widget.style ?? DefaultTextStyle.of(context).style;
    final spans = <InlineSpan>[];
    var last = 0;
    var spoilerIndex = 0;
    for (final m in _token.allMatches(widget.text)) {
      if (m.start > last) spans.add(TextSpan(text: widget.text.substring(last, m.start)));
      if (m.group(1) != null) {
        spans.add(TextSpan(text: m.group(1), style: const TextStyle(fontWeight: FontWeight.w800)));
      } else if (m.group(2) != null) {
        final i = spoilerIndex++;
        final shown = _revealed.contains(i);
        final r = TapGestureRecognizer()..onTap = () => setState(() => shown ? _revealed.remove(i) : _revealed.add(i));
        _recognizers.add(r);
        spans.add(TextSpan(
          text: m.group(2),
          recognizer: r,
          semanticsLabel: shown ? m.group(2) : 'Spoiler, tap to reveal',
          style: shown
              ? TextStyle(backgroundColor: c.surfaceHigh)
              : TextStyle(color: Colors.transparent, backgroundColor: c.inkMuted, decorationColor: Colors.transparent),
        ));
      } else if (m.group(3) != null || m.group(4) != null) {
        spans.add(TextSpan(text: m.group(3) ?? m.group(4), style: const TextStyle(fontStyle: FontStyle.italic)));
      } else if (m.group(5) != null) {
        final username = m.group(5)!;
        final r = TapGestureRecognizer()..onTap = () => Routes.user(context, username);
        _recognizers.add(r);
        spans.add(TextSpan(text: '@$username', recognizer: r, style: TextStyle(color: c.accent, fontWeight: FontWeight.w700)));
      }
      last = m.end;
    }
    if (last < widget.text.length) spans.add(TextSpan(text: widget.text.substring(last)));
    return Text.rich(
      TextSpan(style: base, children: spans),
      maxLines: widget.maxLines,
      overflow: widget.maxLines == null ? null : TextOverflow.ellipsis,
    );
  }
}

/// Plain-text version for previews and share text (markup removed, spoilers hidden).
String stripPostMarkup(String text) => text
    .replaceAllMapped(RegExp(r'\|\|(.+?)\|\|', dotAll: true), (_) => '[spoiler]')
    .replaceAllMapped(RegExp(r'\*\*(.+?)\*\*', dotAll: true), (m) => m.group(1)!)
    .replaceAllMapped(RegExp(r'(?<![\w*])\*(?!\s)(.+?)(?<!\s)\*(?!\w)'), (m) => m.group(1)!)
    .replaceAllMapped(RegExp(r'(?<!\w)_(?!\s)(.+?)(?<!\s)_(?!\w)'), (m) => m.group(1)!);

/// Bold / italic / spoiler / mention buttons for a text field.
class FormattingToolbar extends StatelessWidget {
  const FormattingToolbar({super.key, required this.controller, this.focusNode});
  final TextEditingController controller;
  final FocusNode? focusNode;

  void _wrap(String left, String right, String placeholder) {
    final v = controller.value;
    final sel = v.selection.isValid ? v.selection : TextSelection.collapsed(offset: v.text.length);
    final selected = sel.textInside(v.text);
    final inner = selected.isEmpty ? placeholder : selected;
    final replaced = '$left$inner$right';
    final text = v.text.replaceRange(sel.start, sel.end, replaced);
    controller.value = TextEditingValue(
      text: text,
      selection: selected.isEmpty
          ? TextSelection(baseOffset: sel.start + left.length, extentOffset: sel.start + left.length + inner.length)
          : TextSelection.collapsed(offset: sel.start + replaced.length),
    );
    focusNode?.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    Widget btn(String tooltip, Widget icon, VoidCallback onTap) => IconButton(
          tooltip: tooltip,
          onPressed: onTap,
          icon: icon,
          color: c.inkMuted,
        );
    return Row(children: [
      btn('Bold', const Icon(Icons.format_bold_rounded), () => _wrap('**', '**', 'bold')),
      btn('Italic', const Icon(Icons.format_italic_rounded), () => _wrap('*', '*', 'italic')),
      btn('Spoiler', const Icon(Icons.visibility_off_outlined), () => _wrap('||', '||', 'spoiler')),
      btn('Mention someone', const Icon(Icons.alternate_email_rounded), () => _wrap('@', '', 'username')),
      Expanded(
        child: Text(
          '**bold** *italic* ||spoiler|| @user',
          textAlign: TextAlign.end,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(color: c.inkFaint),
        ),
      ),
    ]);
  }
}
