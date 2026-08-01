import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/post/repository/post_repository.dart';

void main() {
  group('configureDependencies', () {
    tearDown(getIt.reset);

    test('registers the repository and its HTTP client', () async {
      await configureDependencies();

      expect(getIt.isRegistered<PostRepository>(), isTrue);
      expect(getIt.isRegistered<http.Client>(), isTrue);
      expect(getIt<PostRepository>(), isA<PostRepository>());
    });

    test('resolves the repository as a singleton', () async {
      await configureDependencies();

      expect(getIt<PostRepository>(), same(getIt<PostRepository>()));
    });

    test('can be called twice without throwing on re-registration', () async {
      await configureDependencies();
      await configureDependencies();

      expect(getIt<PostRepository>(), isA<PostRepository>());
    });
  });
}
