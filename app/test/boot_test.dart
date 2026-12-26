import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raqam/boot.dart';

void main() {
  testWidgets('load fail ho to wajah screen par aati hai', (tester) async {
    await tester.pumpWidget(BootScreen(
      load: () async => throw StateError('test-masla'),
      builder: (_) => const SizedBox(),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('test-masla'), findsOneWidget);
  });
}
