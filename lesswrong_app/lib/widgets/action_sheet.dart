import 'package:lesswrong_app/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// One choice in an [showActionSheet].
class SheetAction {
  const SheetAction({
    required this.icon,
    required this.label,
    required this.onSelected,
    this.hint,
    this.isDestructive = false,
  });

  final IconData icon;
  final String label;
  final String? hint;
  final VoidCallback onSelected;
  final bool isDestructive;
}

/// Offers [actions] in a bottom sheet, within reach of a thumb. [header] sits
/// above them, for example a preview of what they apply to.
Future<void> showActionSheet(
  BuildContext context, {
  required List<SheetAction> actions,
  Widget? header,
}) => showModalBottomSheet<void>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  builder: (context) {
    final colors = Theme.of(context).colorScheme;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.8,
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ?header,
              for (final action in actions)
                ListTile(
                  leading: Icon(
                    action.icon,
                    color: action.isDestructive ? colors.error : null,
                  ),
                  title: Text(
                    action.label,
                    style: action.isDestructive
                        ? TextStyle(color: colors.error)
                        : null,
                  ),
                  subtitle: action.hint == null ? null : Text(action.hint!),
                  onTap: () {
                    Navigator.pop(context);
                    action.onSelected();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  },
);
