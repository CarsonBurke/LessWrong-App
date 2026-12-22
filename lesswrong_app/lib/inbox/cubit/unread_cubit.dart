import 'package:bloc/bloc.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/repositories/repositories.dart';

/// How many notifications have come in since the user last looked, for the
/// badge on the inbox tab.
class UnreadCubit extends Cubit<int> {
  UnreadCubit(this._inbox) : super(0);

  final InboxRepository _inbox;

  Future<void> refresh() async {
    try {
      final count = await _inbox.fetchUnreadCount();
      if (!isClosed) emit(count);
    } on ApiException {
      // The badge keeps its last value.
    }
  }

  void clear() => emit(0);
}
