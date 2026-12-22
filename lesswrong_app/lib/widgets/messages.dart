import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/widgets/app_error_view.dart';
import 'package:material_ui/material_ui.dart';

extension Messages on BuildContext {
  /// Shows a brief message, replacing any that is still up.
  void showMessage(String text, {SnackBarAction? action}) =>
      ScaffoldMessenger.of(this).showMessage(text, action: action);

  void showFailure(ApiException error) =>
      showMessage(error.localizedMessage(l10n));
}

/// For telling the outcome of something after what began it has closed.
extension LateMessages on ScaffoldMessengerState {
  /// Shows a brief message, replacing any that is still up.
  void showMessage(String text, {SnackBarAction? action}) => this
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(text),
        action: action,
        // An action would otherwise keep the message up until dismissed.
        persist: false,
      ),
    );
}

/// Asks before doing something that cannot be taken back.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String action,
  String? message,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: message == null ? null : Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(context.l10n.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}
