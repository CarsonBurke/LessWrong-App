import 'package:get_it/get_it.dart';
import 'package:http/http.dart' as http;
import 'package:lesswrong_app/post/repository/post_repository.dart';

/// The app's service locator.
final GetIt getIt = GetIt.instance;

/// Registers everything the widget tree resolves at runtime.
///
/// Safe to call more than once; existing registrations are replaced so tests
/// can install fakes without leaking state between cases.
Future<void> configureDependencies() async {
  await getIt.reset();
  getIt
    ..registerLazySingleton<http.Client>(
      http.Client.new,
      dispose: (client) => client.close(),
    )
    ..registerLazySingleton<PostRepository>(
      () => PostRepository(client: getIt<http.Client>()),
      dispose: (repository) => repository.close(),
    );
}
