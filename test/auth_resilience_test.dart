import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guru_analysis_terminal/main.dart';

void main() {
  const cloudflare526Html = '''
<!DOCTYPE html>
<html class="no-js" lang="en-US">
<head>
<title>supabase.co | 526: Invalid SSL certificate</title>
</head>
<body>
<div id="cf-wrapper">
  <div id="cf-error-details">
    <span>Invalid SSL certificate</span>
    <span>Error code 526</span>
    <a href="https://www.cloudflare.com/5xx-error-landing?utm_source=errorcode_526&utm_campaign=2406-da12.hibernation-pool-ap-northeast-2.supabase.com">cloudflare.com</a>
  </div>
</div>
</body>
</html>
''';

  test('sanitizeAuthErrorMessage replaces Cloudflare 526 hibernation HTML in ZH and EN', () {
    expect(isRawHtmlAuthPayload(cloudflare526Html), isTrue);
    expect(isSupabaseSsl526Error(cloudflare526Html), isTrue);
    expect(isTransientAuthGatewayError(cloudflare526Html), isTrue);

    final zh = sanitizeAuthErrorMessage(cloudflare526Html, AppLanguage.zh);
    expect(zh, contains('526'));
    expect(zh, contains('休眠唤醒'));
    expect(zh.toLowerCase(), isNot(contains('<!doctype')));
    expect(zh.toLowerCase(), isNot(contains('<html')));

    final en = sanitizeAuthErrorMessage(cloudflare526Html, AppLanguage.en);
    expect(en, contains('526'));
    expect(en.toLowerCase(), contains('hibernation'));
    expect(en.toLowerCase(), isNot(contains('<!doctype')));
    expect(en.toLowerCase(), isNot(contains('<html')));
    expect(RegExp(r'[\u4E00-\u9FFF]').hasMatch(en), isFalse);

    expect(
      sanitizeAuthErrorMessage('Supabase auth did not initialize.', AppLanguage.en),
      'Supabase auth did not initialize.',
    );
  });

  testWidgets('LoginScreen sanitizes raw 526 HTML error message cleanly on desktop and mobile', (
    tester,
  ) async {
    for (final entry in <(Size, AppLanguage, String)>[
      (const Size(1280, 900), AppLanguage.zh, '休眠唤醒'),
      (const Size(390, 844), AppLanguage.en, 'hibernation'),
    ]) {
      tester.view.physicalSize = entry.$1;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        LanguageScope(
          language: entry.$2,
          child: MaterialApp(
            home: LoginScreen(
              authConfigured: true,
              localBypassEnabled: false,
              authMessage: cloudflare526Html,
              language: entry.$2,
              onLanguage: (_) {},
              onGoogle: () {},
              onLocal: () {},
              onRetry: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining(entry.$3), findsOneWidget);
      expect(find.textContaining('<!DOCTYPE'), findsNothing);
      expect(find.textContaining('<title>'), findsNothing);
      expect(tester.takeException(), isNull);
    }
  });
}
