import 'package:get_it/get_it.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/audio/media_session.dart';
import 'package:lesswrong_app/auth/web_session.dart';
import 'package:lesswrong_app/content/content_parser.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/storage/storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart' show Database;

/// The app's service locator.
final GetIt getIt = GetIt.instance;

/// Registers everything the widget tree resolves at runtime.
///
/// Safe to call more than once; existing registrations are replaced so tests
/// can install fakes without leaking state between cases. The parameters exist
/// for them too.
Future<void> configureDependencies({
  LessWrongApi? api,
  ImageUploader? imageUploader,
  Database? database,
}) async {
  await getIt.reset();
  final (db, preferences) = await (
    database == null ? LocalDatabase.open() : Future.value(database),
    SharedPreferences.getInstance(),
  ).wait;
  getIt
    ..registerSingleton<Database>(db, dispose: (db) => db.close())
    ..registerSingleton(preferences)
    ..registerSingleton(api ?? LessWrongApi())
    ..registerSingleton(imageUploader ?? ImageUploader())
    ..registerSingleton(const WebSession())
    ..registerSingleton(MediaSession())
    ..registerSingleton(ContentCache())
    ..registerSingleton(DocumentCache(db))
    ..registerSingleton(ReadingStore(db))
    ..registerFactoryParam<DraftStore, String?, void>(
      (account, _) => DraftStore(db, account: account),
    )
    ..registerSingleton(Outbox())
    ..registerSingleton(SavedPostsStore(db))
    ..registerSingleton(SearchHistoryStore(db))
    ..registerSingleton(CachedApi(getIt(), getIt()))
    ..registerSingleton(PostsRepository(getIt(), getIt()))
    ..registerSingleton(CommentsRepository(getIt(), getIt()))
    ..registerSingleton(TagsRepository(getIt(), getIt()))
    ..registerSingleton(LibraryRepository(getIt(), getIt()))
    ..registerSingleton(ReviewRepository(getIt(), getIt()))
    ..registerSingleton(UsersRepository(getIt(), getIt()))
    ..registerSingleton(SubscriptionsRepository(getIt(), getIt()))
    ..registerSingleton(GroupsRepository(getIt()))
    ..registerSingleton(
      NarrationsRepository(getIt(), getIt(), NarrationCache()),
    )
    ..registerSingleton(InboxRepository(getIt(), getIt()))
    ..registerSingleton(SearchRepository(getIt()))
    ..registerSingleton(VotesRepository(getIt()))
    ..registerSingleton(SavedPostsRepository(getIt(), getIt(), getIt()))
    ..registerSingleton(
      AuthRepository(
        api: getIt(),
        cache: getIt(),
        searches: getIt(),
        secureStorage: AuthRepository.secureStorage,
        preferences: preferences,
        webSession: getIt(),
      ),
    );
}
