import 'package:flutter_test/flutter_test.dart';
import 'package:sendmoney/app/app.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

void main() {
  testWidgets('SendMoney app smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: SendMoneyApp()));
    expect(find.byType(SendMoneyApp), findsOneWidget);
  });
}
