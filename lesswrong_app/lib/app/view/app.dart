import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/api/api_config.dart';
import 'package:lesswrong_app/app/router.dart';
import 'package:lesswrong_app/audio/audio.dart';
import 'package:lesswrong_app/auth/cubit/auth_cubit.dart';
import 'package:lesswrong_app/background/notification_poller.dart';
import 'package:lesswrong_app/inbox/cubit/unread_cubit.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/library/cubit/saved_posts_cubit.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/navigation/open_link.dart';
import 'package:lesswrong_app/navigation/site_links.dart';
import 'package:lesswrong_app/settings/cubit/settings_cubit.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/voting/interactions_cubit.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// The root of the app: the state every page shares, and the router.
class App extends StatelessWidget {
  const App({this.initialUser, super.key});

  /// The account restored from the last run.
  final CurrentUser? initialUser;

  @override
  Widget build(BuildContext context) => MultiBlocProvider(
    providers: [
      BlocProvider(create: (_) => SettingsCubit(getIt())),
      BlocProvider(
        create: (_) => AuthCubit(getIt(), getIt(), initialUser: initialUser),
      ),
      BlocProvider(create: (_) => InteractionsCubit(getIt(), getIt(), getIt())),
      BlocProvider(create: (_) => UnreadCubit(getIt())),
      BlocProvider(
        create: (_) => SavedPostsCubit(getIt(), imageWidth: _textWidth),
      ),
      BlocProvider(
        create: (context) {
          final settings = context.read<SettingsCubit>().state;
          return ListeningCubit(
            posts: getIt(),
            narrations: getIt(),
            readings: getIt(),
            session: getIt(),
            speed: settings.speechRate,
            preferredVoice: settings.narrationVoice,
          );
        },
      ),
    ],
    child: const _AppView(),
  );

  /// How wide a post's text is with the device held upright, in pixels.
  static int _textWidth() {
    final view = PlatformDispatcher.instance.views.first;
    final width = math.min(
      view.physicalSize.shortestSide / view.devicePixelRatio,
      AppSpacing.readableWidth,
    );
    return ((width - 2 * AppSpacing.readingGutter) * view.devicePixelRatio)
        .ceil();
  }
}

class _AppView extends StatefulWidget {
  const _AppView();

  @override
  State<_AppView> createState() => _AppViewState();
}

class _AppViewState extends State<_AppView> with WidgetsBindingObserver {
  /// How often the inbox badge is checked while the app is open.
  static const _pollInterval = Duration(minutes: 2);

  late final GoRouter _router = createRouter();
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    // Registered before the router's own listener, so links arrive here first.
    WidgetsBinding.instance.addObserver(this);
    unawaited(context.read<SavedPostsCubit>().load());
    unawaited(
      NotificationPoller.initialize(
        onOpened: (link) => WidgetsBinding.instance.addPostFrameCallback(
          (_) => _open(ApiConfig.baseUri.resolve(link)),
        ),
      ),
    );
    // The system can start the app without showing it, as when a button on a
    // headset is pressed. Then there is nobody to keep things current for.
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      _onForeground();
    }
    final launchLink = Uri.tryParse(
      PlatformDispatcher.instance.defaultRouteName,
    );
    if (launchLink != null && launchLink.hasAuthority) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _open(launchLink));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _onForeground();
    } else if (state == AppLifecycleState.paused) {
      _poll?.cancel();
    }
  }

  void _onForeground() {
    unawaited(context.read<AuthCubit>().refresh());
    _checkInbox();
    _poll?.cancel();
    _poll = Timer.periodic(_pollInterval, (_) => _checkInbox());
    _schedulePolling();
  }

  void _schedulePolling() {
    unawaited(
      NotificationPoller.schedule(
        isEnabled:
            context.read<AuthCubit>().state.isSignedIn &&
            context.read<SettingsCubit>().state.backgroundNotifications,
      ),
    );
  }

  void _checkInbox() {
    if (context.read<AuthCubit>().state.isSignedIn) {
      unawaited(context.read<UnreadCubit>().refresh());
    }
  }

  /// Links from other apps open on top of whatever is on screen, so that going
  /// back returns there.
  @override
  Future<bool> didPushRouteInformation(RouteInformation information) async {
    if (!information.uri.hasAuthority) return false;
    _open(information.uri);
    return true;
  }

  void _open(Uri link) {
    final context = rootNavigatorKey.currentContext;
    if (context == null) return;
    // A sheet belongs to the page it was opened on.
    Navigator.of(context).popUntil((route) => route is! PopupRoute);
    final location = SiteLinks.resolve(link);
    if (location == null) {
      unawaited(openInBrowser(context, link));
    } else {
      unawaited(openLocation(context, location));
    }
  }

  void _onAccountChanged(BuildContext context, AuthState auth) {
    context.read<InteractionsCubit>().reset();
    final unread = context.read<UnreadCubit>()..clear();
    if (auth.isSignedIn) unawaited(unread.refresh());
    _schedulePolling();
  }

  void _onListening(BuildContext context, ListeningState state) {
    context.read<SettingsCubit>().update(
      (settings) => settings.copyWith(
        speechRate: state.speed,
        narrationVoice: state.preferredVoice,
      ),
    );
    // A post heard counts as a post read.
    if (state.post case final post?) {
      unawaited(
        context.read<InteractionsCubit>().setRead(
          post.id,
          isRead: true,
          sync: context.read<AuthCubit>().state.isSignedIn,
        ),
      );
    }
    if (state.failures > _listeningFailures) {
      _listeningFailures = state.failures;
      context.showMessage(context.l10n.listenFailed);
    }
  }

  int _listeningFailures = 0;

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (theme, reading) = context
        .select<SettingsCubit, (ReadingTheme, ReadingPreferences)>(
          (settings) => (settings.state.theme, settings.state.reading),
        );
    return MaterialApp.router(
      onGenerateTitle: (context) => context.l10n.appTitle,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(theme.palette ?? AppPalette.light, reading),
      darkTheme: AppTheme.build(theme.palette ?? AppPalette.dark, reading),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: _router,
      builder: (context, child) => MultiBlocListener(
        listeners: [
          BlocListener<AuthCubit, AuthState>(
            listenWhen: (previous, current) =>
                previous.user?.id != current.user?.id,
            listener: _onAccountChanged,
          ),
          BlocListener<SettingsCubit, AppSettings>(
            listenWhen: (previous, current) =>
                previous.backgroundNotifications !=
                current.backgroundNotifications,
            listener: (_, _) => _schedulePolling(),
          ),
          BlocListener<InteractionsCubit, InteractionsState>(
            listenWhen: (previous, current) =>
                current.failure != null && previous.failure != current.failure,
            listener: (context, state) =>
                context.showFailure(state.failure!.error),
          ),
          BlocListener<SavedPostsCubit, SavedPostsState>(
            listenWhen: (previous, current) =>
                current.failure != null && previous.failure != current.failure,
            listener: (context, state) => context.showFailure(state.failure!),
          ),
          BlocListener<ListeningCubit, ListeningState>(
            listenWhen: (previous, current) =>
                previous.speed != current.speed ||
                previous.failures != current.failures ||
                previous.preferredVoice != current.preferredVoice ||
                previous.post?.id != current.post?.id,
            listener: _onListening,
          ),
        ],
        child: _SystemBars(
          child: ListeningDock(
            navigatorKey: rootNavigatorKey,
            child: child!,
          ),
        ),
      ),
    );
  }
}

/// Lets pages draw behind the status and navigation bars, with icons that can
/// be read on the current theme.
class _SystemBars extends StatelessWidget {
  const _SystemBars({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final icons = isDark ? Brightness.light : Brightness.dark;
    return AnnotatedRegion(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: icons,
        statusBarBrightness: Theme.of(context).brightness,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: icons,
        systemNavigationBarContrastEnforced: false,
      ),
      child: child,
    );
  }
}
