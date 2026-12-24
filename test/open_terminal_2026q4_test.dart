import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guru_analysis_terminal/main.dart';

void main() {
  testWidgets(
    'OpenTerminalShell provides full 4-tab zero-login parity on Desktop (1440x900) and Mobile (390x844) with zero overflow',
    (WidgetTester tester) async {
      for (final spec in <(Size, AppLanguage, bool)>[
        (const Size(1440, 900), AppLanguage.zh, true),
        (const Size(390, 844), AppLanguage.zh, false),
        (const Size(390, 844), AppLanguage.en, false),
      ]) {
        tester.view.physicalSize = spec.$1;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        var currency = AppCurrency.usd;
        var loginRequested = false;

        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) => CurrencyScope(
              currency: currency,
              child: LanguageScope(
                language: spec.$2,
                child: MaterialApp(
                  home: OpenTerminalShell(
                    api: ApiClient(() => ''),
                    isAuthenticated: false,
                    userEmail: '',
                    userName: '',
                    language: spec.$2,
                    currency: currency,
                    routeUri: Uri.parse('/'),
                    routeRevision: 0,
                    onLanguage: (_) {},
                    onCurrency: (next) => setState(() => currency = next),
                    onRequestLogin: () => loginRequested = true,
                    onLogout: () {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        final prefix = spec.$3 ? 'nav-rail' : 'nav-mobile';
        expect(find.byKey(ValueKey('$prefix-radar')), findsOneWidget);
        expect(find.byKey(ValueKey('$prefix-fire')), findsOneWidget);
        expect(find.byKey(ValueKey('$prefix-copycat')), findsOneWidget);
        expect(find.byKey(ValueKey('$prefix-portfolio')), findsOneWidget);

        // Toggle currency USD -> CNY
        await tester.tap(find.byKey(const ValueKey('currency-toggle-cny')));
        await tester.pump();
        expect(currency, AppCurrency.cny);

        // Navigate to Tab 4 (Portfolio Demo Preview) without login
        await tester.tap(find.byKey(ValueKey('$prefix-portfolio')));
        await tester.pump();
        expect(find.byKey(const ValueKey('portfolio-demo-banner')), findsOneWidget);
        expect(find.byKey(const ValueKey('portfolio-demo-login-btn')), findsOneWidget);

        // Tap login button from Demo Preview
        await tester.tap(find.byKey(const ValueKey('portfolio-demo-login-btn')));
        await tester.pump();
        expect(loginRequested, isTrue);

        expect(tester.takeException(), isNull);
      }
    },
  );
}
