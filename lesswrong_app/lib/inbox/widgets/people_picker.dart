import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/auth/require_account.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/search/widgets/search_picker.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// Finds somebody by name. Returns `null` if nobody was chosen.
Future<SearchHit?> showPeoplePicker(BuildContext context) => showSearchPicker(
  context,
  index: SearchIndex.users,
  hint: context.l10n.messageFindPerson,
  leading: (hit) => InitialAvatar(hit.title),
  detail: (hit) => context.l10n.postKarma(hit.score),
);

/// Opens the conversation with a user, starting one if there is none.
Future<void> openConversationWith(BuildContext context, String userId) async {
  final user = context.requireAccount();
  if (user == null) return;
  try {
    final id = await getIt<InboxRepository>().startConversation([
      user.id,
      userId,
    ]);
    if (context.mounted) await context.push('/inbox/$id');
  } on ApiException catch (error) {
    if (context.mounted) context.showFailure(error);
  }
}
