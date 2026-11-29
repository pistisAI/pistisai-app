import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:re_highlight/languages/bash.dart';
import 'package:re_highlight/languages/cpp.dart';
import 'package:re_highlight/languages/css.dart';
import 'package:re_highlight/languages/dart.dart';
import 'package:re_highlight/languages/go.dart';
import 'package:re_highlight/languages/java.dart';
import 'package:re_highlight/languages/javascript.dart';
import 'package:re_highlight/languages/json.dart';
import 'package:re_highlight/languages/kotlin.dart';
import 'package:re_highlight/languages/markdown.dart';
import 'package:re_highlight/languages/python.dart';
import 'package:re_highlight/languages/rust.dart';
import 'package:re_highlight/languages/sql.dart';
import 'package:re_highlight/languages/typescript.dart';
import 'package:re_highlight/languages/xml.dart';
import 'package:re_highlight/languages/yaml.dart';
import 'package:re_highlight/re_highlight.dart';
import 'package:re_highlight/styles/atom-one-dark.dart';
import 'package:re_highlight/styles/atom-one-light.dart';

import '../config/theme.dart';
import '../l10n/app_localizations.dart';

/// Offline syntax highlighting for fenced code blocks in chat.
///
/// Uses the pure-Dart `re_highlight` grammars bundled with the app: no
/// network access, no remote fonts, no platform channels.
class CodeHighlighter {
  CodeHighlighter._();

  static final Map<String, Mode> _languages = <String, Mode>{
    'bash': langBash,
    'cpp': langCpp,
    'css': langCss,
    'dart': langDart,
    'go': langGo,
    'java': langJava,
    'javascript': langJavascript,
    'json': langJson,
    'kotlin': langKotlin,
    'markdown': langMarkdown,
    'python': langPython,
    'rust': langRust,
    'sql': langSql,
    'typescript': langTypescript,
    'xml': langXml,
    'yaml': langYaml,
  };

  static const Map<String, String> _aliases = <String, String>{
    'sh': 'bash',
    'shell': 'bash',
    'zsh': 'bash',
    'c': 'cpp',
    'c++': 'cpp',
    'h': 'cpp',
    'js': 'javascript',
    'jsx': 'javascript',
    'ts': 'typescript',
    'tsx': 'typescript',
    'py': 'python',
    'python3': 'python',
    'rs': 'rust',
    'kt': 'kotlin',
    'md': 'markdown',
    'yml': 'yaml',
    'html': 'xml',
    'svg': 'xml',
    'golang': 'go',
  };

  static final Highlight _highlight = () {
    final h = Highlight();
    _languages.forEach(h.registerLanguage);
    return h;
  }();

  /// Canonical grammar name for a fence info string, or null if unsupported.
  static String? canonicalLanguage(String? language) {
    if (language == null) {
      return null;
    }
    final key = language.trim().toLowerCase();
    if (key.isEmpty) {
      return null;
    }
    final name = _aliases[key] ?? key;
    return _languages.containsKey(name) ? name : null;
  }

  /// Highlighted spans for [code], or null when the language is unknown or
  /// highlighting fails (callers then render plain monospace text).
  static TextSpan? highlight(
    String code,
    String? language, {
    required TextStyle baseStyle,
    required bool dark,
  }) {
    final name = canonicalLanguage(language);
    if (name == null) {
      return null;
    }
    try {
      final result = _highlight.highlight(code: code, language: name);
      final renderer = TextSpanRenderer(
        baseStyle,
        dark ? atomOneDarkTheme : atomOneLightTheme,
      );
      result.render(renderer);
      return renderer.span;
    } catch (_) {
      return null;
    }
  }
}

/// `flutter_markdown_plus` builder for fenced code blocks (`pre` elements).
/// Inline code is untouched.
class CodeBlockBuilder extends MarkdownElementBuilder {
  @override
  bool isBlockElement() => true;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    String? language;
    final children = element.children;
    if (children != null && children.isNotEmpty) {
      final first = children.first;
      if (first is md.Element) {
        final cls = first.attributes['class'];
        if (cls != null && cls.startsWith('language-')) {
          language = cls.substring('language-'.length);
        }
      }
    }
    var code = element.textContent;
    if (code.endsWith('\n')) {
      code = code.substring(0, code.length - 1);
    }
    return CodeBlock(code: code, language: language);
  }
}

class CodeBlock extends StatelessWidget {
  final String code;
  final String? language;

  const CodeBlock({super.key, required this.code, this.language});

  Future<void> _copy(BuildContext context) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final copied = AppLocalizations.of(context).codeBlockCopied;
    await Clipboard.setData(ClipboardData(text: code));
    messenger?.showSnackBar(
      SnackBar(content: Text(copied), duration: const Duration(seconds: 2)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = AppTheme.colorsOf(context);
    final dark = theme.brightness == Brightness.dark;
    final l10n = AppLocalizations.of(context);
    final palette = dark ? atomOneDarkTheme : atomOneLightTheme;
    final label = language?.trim() ?? '';
    final baseStyle = (theme.textTheme.bodySmall ?? const TextStyle()).copyWith(
      fontFamily: 'monospace',
      height: 1.4,
      color: palette['root']?.color,
    );
    final highlighted = CodeHighlighter.highlight(
      code,
      language,
      baseStyle: baseStyle,
      dark: dark,
    );

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: palette['root']?.backgroundColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.secondary.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 12, right: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    key: const ValueKey('code_block_language'),
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: baseStyle.color?.withValues(alpha: 0.7),
                    ),
                  ),
                ),
                IconButton(
                  key: const ValueKey('code_block_copy'),
                  tooltip: l10n.codeBlockCopyTooltip,
                  iconSize: 16,
                  visualDensity: VisualDensity.compact,
                  color: baseStyle.color,
                  icon: const Icon(Icons.copy),
                  onPressed: () => _copy(context),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: SelectableText.rich(
              highlighted ?? TextSpan(text: code, style: baseStyle),
              key: const ValueKey('code_block_text'),
              style: baseStyle,
            ),
          ),
        ],
      ),
    );
  }
}
