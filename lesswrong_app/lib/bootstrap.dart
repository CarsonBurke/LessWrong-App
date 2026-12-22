import 'dart:async';
import 'dart:developer';

import 'package:bloc/bloc.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:lesswrong_app/app/app.dart';
import 'package:lesswrong_app/app/view/start_failure_app.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/storage/storage.dart';

/// Reports errors that reach a bloc. States are not logged: they hold whole
/// posts and threads.
class AppBlocObserver extends BlocObserver {
  const AppBlocObserver();

  @override
  void onError(BlocBase<dynamic> bloc, Object error, StackTrace stackTrace) {
    log('onError(${bloc.runtimeType})', error: error, stackTrace: stackTrace);
    super.onError(bloc, error, stackTrace);
  }
}

/// Starts the app.
Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();

  FlutterError.onError = (details) {
    // The framework abbreviates every error after the first unless told not to.
    if (kDebugMode) {
      FlutterError.dumpErrorToConsole(details, forceReport: true);
    } else {
      log(details.exceptionAsString(), stackTrace: details.stack);
    }
  };
  PlatformDispatcher.instance.onError = (error, stackTrace) {
    // Left alone, the engine prints it.
    if (kDebugMode) return false;
    log('$error', stackTrace: stackTrace);
    return true;
  };
  Bloc.observer = const AppBlocObserver();

  unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
  LicenseRegistry.addLicense(_fontLicenses);

  await _start();
}

Future<void> _start() async {
  final CurrentUser? user;
  try {
    await configureDependencies();
    user = await getIt<AuthRepository>().restore();
  } on Object catch (error, stackTrace) {
    log('Could not start', error: error, stackTrace: stackTrace);
    runApp(
      StartFailureApp(
        onRetry: _start,
        onErase: () async {
          await LocalDatabase.delete();
          await _start();
        },
      ),
    );
    return;
  }

  runApp(App(initialUser: user));

  // Housekeeping can wait until the first screen has loaded.
  Timer(const Duration(seconds: 20), () {
    unawaited(getIt<DocumentCache>().evict());
  });
}

Stream<LicenseEntry> _fontLicenses() async* {
  for (final (family, file) in const [
    ('ET Book', 'ETBook-LICENSE'),
    ('Literata', 'Literata-OFL'),
    ('Atkinson Hyperlegible Next', 'AtkinsonHyperlegibleNext-OFL'),
    ('Inter', 'Inter-OFL'),
    ('JetBrains Mono', 'JetBrainsMono-OFL'),
  ]) {
    yield LicenseEntryWithLineBreaks([
      family,
    ], await rootBundle.loadString('assets/fonts/$file.txt'));
  }
}
