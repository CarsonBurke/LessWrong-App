import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lesswrong_app/resource/resource.dart';
import 'package:lesswrong_app/widgets/app_error_view.dart';
import 'package:lesswrong_app/widgets/branded_progress_indicator.dart';
import 'package:lesswrong_app/widgets/refresh_view.dart';
import 'package:lesswrong_app/widgets/sliver_steady_box.dart';
import 'package:lesswrong_app/widgets/stale_notice.dart';
import 'package:material_ui/material_ui.dart';

/// A scrolling page showing one [ResourceCubit] of [T], with the states that
/// come with loading it.
class ResourceView<T> extends StatelessWidget {
  const ResourceView({
    required this.builder,
    this.header = const [],
    this.controller,
    super.key,
  });

  /// Builds the page's slivers.
  final List<Widget> Function(BuildContext context, T data) builder;

  /// Slivers shown in every state, such as the app bar.
  final List<Widget> header;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ResourceCubit<T>>();
    return BlocBuilder<ResourceCubit<T>, ResourceState<T>>(
      builder: (context, state) {
        final data = state.data;
        final error = state.error;
        return RefreshView(
          onRefresh: cubit.load,
          child: CustomScrollView(
            controller: controller,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              ...header,
              if (data == null)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: error == null
                      ? const Center(child: BrandedProgressIndicator())
                      : AppErrorView(error: error, onRetry: cubit.load),
                )
              else ...[
                SliverSteadyBox(
                  child: error == null
                      ? null
                      : StaleNotice(
                          error: error,
                          cachedAt: state.cachedAt,
                          onRetry: cubit.load,
                        ),
                ),
                ...builder(context, data),
              ],
            ],
          ),
        );
      },
    );
  }
}
