import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nspanel_app/ui/keypad.dart';

/// The keypad closes like the sheets do: the round 80 px X, or 30 s untouched.
void main() {
  Future<void> open(WidgetTester t) async {
    t.view.physicalSize = const Size(480, 480);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    late BuildContext ctx;
    await t.pumpWidget(MaterialApp(home: Builder(builder: (c) {
      ctx = c;
      return const SizedBox.expand();
    })));
    unawaited(showKeypadSheet(ctx, title: 'Disarm', accent: Colors.teal, onSubmit: (_) async => true));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Enter the code'), findsOneWidget);
  }

  testWidgets('the round X closes it', (t) async {
    await open(t);
    expect(t.getSize(find.byKey(const ValueKey('round-close'))), const Size(80, 80));
    await t.tap(find.byKey(const ValueKey('round-close')));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Enter the code'), findsNothing);
  });

  testWidgets('30 s untouched closes it; pressing a key starts the time again', (t) async {
    await open(t);
    await t.pump(const Duration(seconds: 20));
    await t.tap(find.text('1'));
    await t.pump(const Duration(seconds: 20));
    expect(find.text('Enter the code'), findsOneWidget);
    await t.pump(const Duration(seconds: 11));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Enter the code'), findsNothing);
  });
}
