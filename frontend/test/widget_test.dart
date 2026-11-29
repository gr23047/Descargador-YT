import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonmusic/main.dart';
import 'package:moonmusic/backend.dart';

class TestBackend extends Backend {
  @override
  Future<void> start() async {
    ready = true;
    message = 'Motor de prueba';
  }
}

void main() {
  testWidgets('Audio and video options switch without layout errors', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1120, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() => tester.view.resetPhysicalSize());
    await tester.pumpWidget(MoonMusicApp(backend: TestBackend()));
    await tester.pump();
    expect(find.text('MoonMusic'), findsOneWidget);
    expect(find.text('MP3'), findsOneWidget);
    await tester.tap(find.text('Video'));
    await tester.pump();
    expect(find.text('MP4'), findsOneWidget);
    expect(find.text('1080p'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Compact window renders without overflow', (tester) async {
    tester.view.physicalSize = const Size(640, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MoonMusicApp(backend: TestBackend()));
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
