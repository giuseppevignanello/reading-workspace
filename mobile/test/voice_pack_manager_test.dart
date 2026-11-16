import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/audio/voice_pack_manager.dart';
import 'package:mobile/audio/voice_pack_store.dart';
import 'package:mobile/audio/voice_pack_catalog.dart';

class ManagerStore extends VoicePackStore {
  var requests = 0;
  var cancellations = 0;
  @override
  Future<void> load() async {}
  @override
  Future<void> install(VoicePack pack) async {
    requests++;
  }

  @override
  void cancel() {
    cancellations++;
    super.cancel();
  }
}

void main() {
  testWidgets(
    'voice manager fits a small screen and opening it makes no download',
    (tester) async {
      final store = ManagerStore();
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      try {
        await tester.pumpWidget(
          MaterialApp(home: VoicePackManager(store: store)),
        );
        await tester.pumpAndSettle();
        expect(store.requests, 0);
        expect(find.text('Offline reading voices'), findsOneWidget);
        expect(find.text('Italiano · Paola'), findsOneWidget);
        await tester.scrollUntilVisible(find.text('English (US) · LJ'), 200);
        expect(find.text('English (US) · LJ'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Supertonic 3 numeric speakers'),
          200,
        );
        expect(tester.takeException(), isNull);
        expect(store.requests, 0);
        final supertonicDownload = find.byKey(
          const ValueKey('download-supertonic-3-expressive-int8-v1'),
        );
        await tester.ensureVisible(supertonicDownload);
        await tester.tap(supertonicDownload);
        await tester.pump();
        expect(find.text('Supertonic model use conditions'), findsOneWidget);
        expect(store.requests, 0);
        await tester.ensureVisible(
          find.text('I accept the Supertonic ethical use conditions'),
        );
        await tester.tap(find.text('I accept the Supertonic ethical use conditions'));
        await tester.pump();
        await tester.ensureVisible(find.text('Accept and download'));
        await tester.tap(find.text('Accept and download'));
        await tester.pump();
        expect(find.text('Supertonic model use conditions'), findsNothing);
        expect(store.requests, 1);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        expect(store.cancellations, 1);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpWidget(const SizedBox.shrink());
      } finally {
        store.dispose();
      }
    },
  );
}
