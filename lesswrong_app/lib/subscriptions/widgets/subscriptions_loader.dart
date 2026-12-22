import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/auth/require_account.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/voting/interactions_cubit.dart';
import 'package:material_ui/material_ui.dart';

/// Finds out which of [subscriptions] the user has, and keeps up with changes
/// made elsewhere in the app.
class SubscriptionsLoader extends StatefulWidget {
  const SubscriptionsLoader({
    required this.subscriptions,
    required this.builder,
    super.key,
  });

  final List<Subscription> subscriptions;

  /// Builds with the state of each subscription, `null` where that is not
  /// known: it is loading, or the user never decided.
  final Widget Function(
    BuildContext context,
    bool? Function(Subscription subscription) isOn, {
    required bool isLoading,
  })
  builder;

  @override
  State<SubscriptionsLoader> createState() => _SubscriptionsLoaderState();
}

class _SubscriptionsLoaderState extends State<SubscriptionsLoader> {
  Map<Subscription, bool>? _loaded;
  String? _userId;

  static const _equality = ListEquality<Subscription>();

  @override
  void didUpdateWidget(SubscriptionsLoader old) {
    super.didUpdateWidget(old);
    if (!_equality.equals(old.subscriptions, widget.subscriptions)) {
      _loaded = null;
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    final (userId, subscriptions) = (_userId, widget.subscriptions);
    if (userId == null) return;
    var loaded = const <Subscription, bool>{};
    try {
      loaded = await getIt<SubscriptionsRepository>().fetch(
        subscriptions,
        userId: userId,
      );
    } on ApiException {
      // Shown as not followed. Changing it will bring up the error if it
      // persists.
    }
    if (mounted &&
        userId == _userId &&
        _equality.equals(subscriptions, widget.subscriptions)) {
      setState(() => _loaded = loaded);
    }
  }

  @override
  Widget build(BuildContext context) {
    final userId = context.watchAccountId();
    if (userId != _userId) {
      _userId = userId;
      _loaded = null;
      unawaited(_load());
    }
    final interactions = context.watch<InteractionsCubit>().state;
    return widget.builder(
      context,
      (subscription) => interactions.subscriptionOf(
        subscription,
        original: _loaded?[subscription],
      ),
      isLoading: userId != null && _loaded == null,
    );
  }
}
