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
                    key: ValueKey('${spec.$1.width.round()}-${spec.$2.name}'),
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
        expect(find.byKey(ValueKey('$prefix-wealth')), findsOneWidget);
        expect(find.byKey(ValueKey('$prefix-plan')), findsOneWidget);
        expect(find.byKey(ValueKey('$prefix-pulse')), findsOneWidget);
        expect(find.byKey(ValueKey('$prefix-smart_money')), findsOneWidget);

        // Default Home ('/') lands directly on Tab 1 (Wealth Home)
        expect(find.byKey(const ValueKey('portfolio-demo-banner')), findsOneWidget);
        expect(find.byKey(const ValueKey('portfolio-demo-login-btn')), findsOneWidget);
        expect(find.byKey(const ValueKey('portfolio-demo-plan-btn')), findsOneWidget);

        // Toggle currency USD -> CNY
        await tester.tap(find.byKey(const ValueKey('currency-toggle-cny')));
        await tester.pump();
        expect(currency, AppCurrency.cny);

        // Tap login button directly from Wealth Home
        await tester.tap(find.byKey(const ValueKey('portfolio-demo-login-btn')));
        await tester.pump();
        expect(loginRequested, isTrue);

        // Switch to Tab 2 (Plan) and Tab 3 (Pulse) with zero overflow
        await tester.tap(find.byKey(ValueKey('$prefix-plan')));
        await tester.pump();
        await tester.tap(find.byKey(ValueKey('$prefix-pulse')));
        await tester.pump();

        expect(tester.takeException(), isNull);
      }
    },
  );
}
