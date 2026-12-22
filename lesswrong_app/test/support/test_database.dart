import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/storage/storage.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

final DatabaseFactory testDatabaseFactory = () {
  sqfliteFfiInit();
  return createDatabaseFactoryFfi(noIsolate: true);
}();

/// A fresh in-memory database with the app's schema, for the running test.
Future<Database> openTestDatabase() async {
  final database = await LocalDatabase.open(
    factory: testDatabaseFactory,
    path: inMemoryDatabasePath,
  );
  addTearDown(database.close);
  return database;
}
