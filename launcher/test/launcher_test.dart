import 'package:athlon_launcher/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  testWidgets('requires a server address on a narrow Android screen', (
    tester,
  ) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 780);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const LauncherApp());
    await tester.pumpAndSettle();
    expect(find.text('Set up server'), findsOneWidget);

    await tester.tap(find.text('Set up server'));
    await tester.pumpAndSettle();
    expect(find.text('Hostname or IPv4 address'), findsOneWidget);

    await tester.tap(find.text('Save server'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a hostname or IPv4 address.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
