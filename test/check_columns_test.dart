import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('inspect Supabase columns', () async {
    print('Initializing Supabase...');
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://poggjnbcysagdumhszex.supabase.co',
      anonKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InBvZ2dqbmJjeXNhZ2R1bWhzemV4Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzMyNTQ4MDEsImV4cCI6MjA4ODgzMDgwMX0.qH0Z0PWCIVI7nEyNjbX9XiAT6PVj47rW9_zH5zl8us4',
      authOptions: const FlutterAuthClientOptions(
        localStorage: EmptyLocalStorage(),
      ),
    );
    
    final client = Supabase.instance.client;
    final tables = [
      'hotels',
      'room_types',
      'rooms',
      'guests',
      'bookings',
      'payments',
      'expenses',
      'message_templates',
      'messages_log',
      'guest_documents'
    ];

    print('Checking column metadata...');
    for (final table in tables) {
      try {
        // We can fetch column details using Postgres view or postgrest select with limit 0
        final res = await client.from(table).select().limit(0);
        print('✅ Table "$table" column check succeeded. Response: $res');
        // Let's also try a select on information_schema.columns
        try {
          final columnsRes = await client
              .from('information_schema.columns')
              .select('column_name, data_type')
              .eq('table_name', table);
          print('Columns for "$table":');
          for (var col in columnsRes) {
            print('  - ${col['column_name']} (${col['data_type']})');
          }
        } catch (inner) {
          print('  (Could not read information_schema: $inner)');
        }
      } catch (e) {
        print('❌ Table "$table" failed: $e');
      }
    }
  });
}
