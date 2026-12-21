import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/widgets/premium_link.dart';

void main() {
  const launcher = MethodChannel('plugins.flutter.io/url_launcher');
  const url = 'https://quolivra.example/premium';

  testWidgets('only an explicit tap opens the configured external page', (
    tester,
  ) async {
    final calls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(launcher, (call) async {
      calls.add(call);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(launcher, null));

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: PremiumLink(landingUrl: url)),
      ),
    );
    expect(calls, isEmpty);
    await tester.tap(find.text('Quolivra Premium'));
    await tester.pumpAndSettle();
    expect(calls.single.method, 'launch');
    expect(calls.single.arguments['url'], url);
    expect(calls.single.arguments['useWebView'], isFalse);
    expect(calls.single.arguments['useSafariVC'], isFalse);
    expect(calls.single.arguments['headers'], isEmpty);
  });

  testWidgets('missing and non-HTTPS destinations disable the link', (
    tester,
  ) async {
    for (final url in ['', 'http://quolivra.example/premium']) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: PremiumLink(landingUrl: url)),
        ),
      );
      expect(tester.widget<ListTile>(find.byType(ListTile)).onTap, isNull);
    }
  });
}
