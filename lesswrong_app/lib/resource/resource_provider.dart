import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lesswrong_app/auth/require_account.dart';
import 'package:lesswrong_app/resource/resource.dart';

/// Loads something for the widgets below, and loads it afresh when somebody
/// signs in or out, since most of what the API returns depends on who asks.
class ResourceProvider<T> extends StatelessWidget {
  const ResourceProvider({required this.watch, required this.child, super.key});

  final Stream<Snapshot<T>> Function() watch;
  final Widget child;

  @override
  Widget build(BuildContext context) => BlocProvider(
    key: ValueKey(context.watchAccountId()),
    create: (_) {
      final cubit = ResourceCubit<T>(watch);
      unawaited(cubit.load());
      return cubit;
    },
    child: child,
  );
}

/// [ResourceProvider] for lists that load page by page.
class PagedProvider<T> extends StatelessWidget {
  const PagedProvider({required this.create, required this.child, super.key});

  final PagedCubit<T> Function() create;
  final Widget child;

  @override
  Widget build(BuildContext context) => BlocProvider(
    key: ValueKey(context.watchAccountId()),
    create: (_) {
      final cubit = create();
      unawaited(cubit.load());
      return cubit;
    },
    child: child,
  );
}

/// Reloads the list below whenever the page it belongs to, a [ResourceCubit]
/// of [P], is refreshed.
class ReloadsWith<P, T> extends StatelessWidget {
  const ReloadsWith({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      BlocListener<ResourceCubit<P>, ResourceState<P>>(
        listenWhen: (previous, current) =>
            !previous.isLoading && current.isLoading,
        listener: (context, _) =>
            unawaited(context.read<PagedCubit<T>>().load()),
        child: child,
      );
}
