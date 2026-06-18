import 'package:lesswrong_app/app/app.dart';
import 'package:lesswrong_app/bootstrap.dart';

Future<void> main() async {
  await bootstrap(() => const App());
}
