import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// Stands in for a page that needs an account.
class SignInPrompt extends StatelessWidget {
  const SignInPrompt({
    required this.icon,
    required this.title,
    required this.message,
    super.key,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => AppEmptyView(
    icon: icon,
    title: title,
    message: message,
    action: FilledButton(
      onPressed: () => context.push('/sign-in'),
      child: Text(context.l10n.signIn),
    ),
  );
}
