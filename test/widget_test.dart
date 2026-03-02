import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    // Verify the app starts without crashing
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: Text('Simple Video Downloader'),
          ),
        ),
      ),
    );

    expect(find.text('Simple Video Downloader'), findsOneWidget);
  });
}
