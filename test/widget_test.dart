import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:notify/main.dart';

void main() {
  testWidgets('NotifyApp renders core bootstrap screen', (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: NotifyApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Notify'), findsOneWidget);
    expect(find.text('Core Foundation Ready'), findsOneWidget);
    expect(find.text('Preview Rute Auth'), findsOneWidget);
  });
}
