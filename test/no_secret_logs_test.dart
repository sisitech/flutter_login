// No credentials in logs: the files below handle passwords, OAuth tokens and
// token responses; none of their logging calls (dprint/print/debugPrint/log)
// may name a token/password/secret/credential or a whole payload (val, res,
// body, data, response other than its statusCode) outside plain string text.
// dprint is debug-only (flutter_utils kDebugMode), but debug/test builds of
// apps still leak these to logcat.
// Run: flutter test test/no_secret_logs_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const List<String> files = <String>['lib/flutter_login.dart'];

final RegExp _call = RegExp(r'\b(dprint|print|debugPrint|log)\s*\(');
final RegExp _string = RegExp(r"'(?:[^'\\]|\\.)*'|" r'"(?:[^"\\]|\\.)*"');
final RegExp _interp = RegExp(r'\$\{([^}]*)\}|\$([A-Za-z_]\w*)');
final RegExp _secret = RegExp(
    r'token(?!Url|\s*!=\s*null)|password|passwd|secret|credential|loginForm|\b(val|res|body|data|formData)\b|\bresponse\b(?!\.statusCode)',
    caseSensitive: false);

String _args(String src, int open) {
  int depth = 0;
  String? quote;
  for (int i = open; i < src.length; i++) {
    final String c = src[i];
    if (quote != null) {
      if (c == r'\') {
        i++;
      } else if (c == quote) {
        quote = null;
      }
    } else if (c == '"' || c == "'") {
      quote = c;
    } else if (c == '(') {
      depth++;
    } else if (c == ')' && --depth == 0) {
      return src.substring(open + 1, i);
    }
  }
  return src.substring(open + 1);
}

String _code(String args) {
  final String interps = _interp.allMatches(args).map((Match m) => m.group(1) ?? m.group(2)).join(' ');
  return '${args.replaceAll(_string, "''")} $interps';
}

void main() {
  test('credential-handling code never logs secrets or token payloads', () {
    final List<String> hits = <String>[];
    for (final String path in files) {
      final String src = <String>[
        for (final String l in File(path).readAsLinesSync()) l.trimLeft().startsWith('//') ? '' : l,
      ].join('\n');
      for (final Match m in _call.allMatches(src)) {
        final String args = _args(src, m.end - 1);
        if (_secret.hasMatch(_code(args))) {
          final int line = '\n'.allMatches(src.substring(0, m.start)).length + 1;
          hits.add('$path:$line ${m.group(1)}(${args.replaceAll(RegExp(r'\s+'), ' ')})');
        }
      }
    }
    expect(hits, isEmpty, reason: 'logging calls that can print secrets:\n${hits.join('\n')}');
  });

  test('the scan catches the shapes it guards against', () {
    bool flags(String args) => _secret.hasMatch(_code(args));
    expect(flags('token'), isTrue);
    expect(flags('body'), isTrue);
    expect(flags('authController.loginForm.value'), isTrue);
    expect(flags('response.body'), isTrue);
    expect(flags('"Login status is \$val"'), isTrue);
    expect(flags('"Refresh Token Please."'), isFalse);
    expect(flags('response.statusCode'), isFalse);
    expect(flags('config.revokeTokenUrl'), isFalse);
    expect(flags('"token set \${token != null}"'), isFalse);
  });
}
