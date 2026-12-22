import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:lesswrong_app/api/api.dart';

/// Tries again once the connection is back, or when the reader returns to the
/// app, if [error] is about the connection. Saying "Offline" is only right for
/// as long as it is true.
class RetryWhenOnline extends StatefulWidget {
  const RetryWhenOnline({
    required this.error,
    required this.onRetry,
    required this.child,
    super.key,
  });

  final ApiException error;
  final VoidCallback? onRetry;
  final Widget child;

  @override
  State<RetryWhenOnline> createState() => _RetryWhenOnlineState();
}

class _RetryWhenOnlineState extends State<RetryWhenOnline> {
  /// A network is there a little before it is of any use.
  static const _settling = Duration(seconds: 1);

  late final AppLifecycleListener _lifecycle;
  StreamSubscription<List<ConnectivityResult>>? _changes;
  Timer? _timer;

  bool get _isOffline => widget.error is NetworkException;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        if (_isOffline) widget.onRetry?.call();
      },
    );
    if (_isOffline) unawaited(_watchConnection());
  }

  /// Being connected and failing all the same is no reason to try again: that
  /// would go on forever. So the connection has to have been away.
  Future<void> _watchConnection() async {
    final connectivity = Connectivity();
    var wasConnected = _isConnected(await connectivity.checkConnectivity());
    if (!mounted) return;
    _changes = connectivity.onConnectivityChanged.listen((connections) {
      final isConnected = _isConnected(connections);
      if (isConnected && !wasConnected) {
        _timer?.cancel();
        _timer = Timer(_settling, () => widget.onRetry?.call());
      }
      wasConnected = isConnected;
    });
  }

  static bool _isConnected(List<ConnectivityResult> connections) =>
      connections.any((connection) => connection != ConnectivityResult.none);

  @override
  void dispose() {
    _lifecycle.dispose();
    _timer?.cancel();
    unawaited(_changes?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
