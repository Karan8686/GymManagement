/// Environment configuration loaded via `--dart-define` with safe defaults.
abstract final class Env {
  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://jwbvsvweyyslanamdkde.supabase.co',
  );

  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue:
        'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Imp3YnZzdndleXlzbGFuYW1ka2RlIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODQ3MjAwMjUsImV4cCI6MjEwMDI5NjAyNX0.qcGA66p-jU2oDXlF8tHY8n0dGYIrVwAnnnimqzsior4',
  );

  static const String googleIosClientId = String.fromEnvironment(
    'GOOGLE_IOS_CLIENT_ID',
    defaultValue:
        '869179861968-hvjrh9u6vvgkvg2hipi2mknofbqt4bo3.apps.googleusercontent.com',
  );

  static const String googleServerClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
    defaultValue:
        '869179861968-ooe584qgq2u2c0jkua1gjdmd53fpofea.apps.googleusercontent.com',
  );
}
