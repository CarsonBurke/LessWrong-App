import 'package:get_it/get_it.dart';
import 'package:lesswrong_app/post/repository/post_repository.dart';

final GetIt getIt = GetIt.instance;

void configureDependencies() {
  getIt.registerLazySingleton<PostRepository>(PostRepository.new);
}
