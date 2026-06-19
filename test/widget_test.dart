import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:sendmoney/app/app.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://onelqfgxcidsxzufglrj.supabase.co',
      anonKey: 'sb_publishable_qStxHqSYXcM9f2K6WaQ00g_ozROBkFe',
    );
  });

  testWidgets('SendMoney app smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: SendMoneyApp()));
    await tester.pump(const Duration(seconds: 4));
    expect(find.byType(SendMoneyApp), findsOneWidget);
  });
}
