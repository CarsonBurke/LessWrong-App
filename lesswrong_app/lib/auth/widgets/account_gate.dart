import 'package:lesswrong_app/auth/require_account.dart';
import 'package:lesswrong_app/auth/widgets/sign_in_prompt.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

/// Shows [page] to those signed in, and starts it afresh for another account.
/// A link can lead anyone to a page that is about an account.
class AccountGate extends StatelessWidget {
  const AccountGate(this.page, {super.key});

  final Widget page;

  @override
  Widget build(BuildContext context) {
    final userId = context.watchAccountId();
    if (userId != null) {
      return KeyedSubtree(key: ValueKey(userId), child: page);
    }
    return Scaffold(
      appBar: AppBar(),
      body: SignInPrompt(
        icon: Icons.lock_outline_rounded,
        title: context.l10n.signInNeeded,
        message: context.l10n.signInNeededHint,
      ),
    );
  }
}
