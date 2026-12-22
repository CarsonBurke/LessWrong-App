import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/branded_progress_indicator.dart';
import 'package:material_ui/material_ui.dart';

/// Compact progress indicator shown at the tail of a paging list.
class LoadingFooter extends StatelessWidget {
  const LoadingFooter({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.all(AppSpacing.lg),
      child: Center(
        child: BrandedProgressIndicator(size: 32),
      ),
    );
  }
}
