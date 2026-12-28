import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../design.dart';
import '../models/addresses.dart';

Future<void> openLink(BuildContext context, String url) async {
  final messenger = ScaffoldMessenger.of(context);
  var opened = false;
  if (isWebUrl(url)) {
    try {
      opened = await launchUrl(
        Uri.parse(url.trim()),
        mode: LaunchMode.externalApplication,
      );
    } on PlatformException {
      opened = false;
    }
  }
  if (!opened) {
    messenger.showSnackBar(SnackBar(content: Text('Could not open $url')));
  }
}

Future<void> copyText(BuildContext context, String text) async {
  final messenger = ScaffoldMessenger.of(context);
  await Clipboard.setData(ClipboardData(text: text));
  messenger.showSnackBar(SnackBar(content: Text('Copied $text')));
}

class AddressRow extends StatelessWidget {
  const AddressRow(this.address, {super.key});

  final Address address;

  @override
  Widget build(BuildContext context) {
    final url = address.url;
    final detail = address.detail;
    final color = url == null
        ? context.colors.primaryText
        : context.colors.accentText;
    return Row(
      children: [
        Expanded(
          child: Semantics(
            link: url != null,
            child: InkWell(
              onTap: url == null ? null : () => openLink(context, url),
              onLongPress: () => copyText(context, address.text),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: ScribeSpacing.minTarget,
                ),
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        detail == null
                            ? address.text
                            : '${address.text} ($detail)',
                        style: context.type.body.copyWith(color: color),
                      ),
                    ),
                    if (url != null) ...[
                      const SizedBox(width: 6),
                      Icon(Icons.open_in_new, size: 16, color: color),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: 'Copy ${address.text}',
          icon: const Icon(Icons.copy, size: 20),
          color: context.colors.tertiaryText,
          onPressed: () => copyText(context, address.text),
        ),
      ],
    );
  }
}

/// Notes shown as Markdown. Pictures are replaced by their description, since
/// loading one would contact a server the user did not choose.
class NotesView extends StatelessWidget {
  const NotesView(this.notes, {super.key});

  final String notes;

  @override
  Widget build(BuildContext context) {
    return SelectionArea(
      child: MarkdownBody(
        data: notes,
        softLineBreak: true,
        onTapLink: (_, href, _) {
          if (href != null) openLink(context, href);
        },
        imageBuilder: (_, _, alt) => Text(
          alt?.isNotEmpty == true ? '[$alt]' : '[Picture]',
          style: context.type.metadata,
        ),
        styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
          p: context.type.body,
          checkbox: context.type.body.copyWith(color: context.colors.accent),
          a: context.type.body.copyWith(
            color: context.colors.accentText,
            decoration: TextDecoration.underline,
          ),
          h1: context.type.wordmark,
          h2: context.type.title.copyWith(fontSize: 19),
          h3: context.type.title,
          code: context.type.body.copyWith(
            fontFamily: 'monospace',
            fontFamilyFallback: const ['Menlo'],
            fontSize: 14,
            backgroundColor: context.colors.canvas,
          ),
          codeblockDecoration: BoxDecoration(
            color: context.colors.canvas,
            borderRadius: BorderRadius.circular(8),
          ),
          blockquoteDecoration: BoxDecoration(
            color: context.colors.canvas,
            borderRadius: BorderRadius.circular(8),
          ),
        ),
      ),
    );
  }
}
