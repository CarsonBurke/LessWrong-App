import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/auth/cubit/auth_cubit.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/widgets/messages.dart';
import 'package:material_ui/material_ui.dart';

extension CurrentAccount on BuildContext {
  /// The signed-in user, for use in callbacks.
  CurrentUser? get account => read<AuthCubit>().state.user;

  /// The signed-in user's id, rebuilding when the account changes.
  String? watchAccountId() =>
      select<AuthCubit, String?>((auth) => auth.state.user?.id);

  /// The signed-in user, or `null` after explaining that one is needed.
  CurrentUser? requireAccount() {
    final user = account;
    if (user == null) {
      showMessage(
        l10n.signInNeeded,
        action: SnackBarAction(
          label: l10n.signIn,
          onPressed: () => push('/sign-in'),
        ),
      );
    }
    return user;
  }
}
