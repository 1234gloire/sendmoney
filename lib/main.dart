import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'app/app.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('fr_FR');
  await Supabase.initialize(
    url: 'https://onelqfgxcidsxzufglrj.supabase.co',
    anonKey: 'sb_publishable_qStxHqSYXcM9f2K6WaQ00g_ozROBkFe',
  );
  runApp(const ProviderScope(child: SendMoneyApp()));
}
