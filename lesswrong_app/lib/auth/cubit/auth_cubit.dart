import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';

/// Who is using the app.
class AuthState extends Equatable {
  const AuthState.signedOut() : user = null;
  const AuthState.signedIn(CurrentUser this.user);

  final CurrentUser? user;

  bool get isSignedIn => user != null;

  @override
  List<Object?> get props => [user];
}

/// Holds the session for the whole app.
class AuthCubit extends Cubit<AuthState> {
  AuthCubit(this._auth, this._users, {CurrentUser? initialUser})
    : super(
        initialUser == null
            ? const AuthState.signedOut()
            : AuthState.signedIn(initialUser),
      );

  final AuthRepository _auth;
  final UsersRepository _users;

  /// Counts who came and went, as the same person may do both.
  int _sessions = 0;

  /// Settings changed here that the server has yet to confirm.
  int _changesUnderWay = 0;

  /// Throws an [ApiException] if the credentials are refused.
  Future<void> signIn(String login, String password) async =>
      _start(await _auth.signIn(login, password));

  Future<void> signInWithToken(String token) async =>
      _start(await _auth.adoptToken(token));

  void _start(CurrentUser user) {
    _sessions++;
    emit(AuthState.signedIn(user));
  }

  Future<void> requestPasswordReset(String email) =>
      _auth.requestPasswordReset(email);

  Future<void> signOut() async {
    _sessions++;
    await _auth.signOut();
    emit(const AuthState.signedOut());
  }

  /// Checks that a restored session is still valid and picks up changes made
  /// on the web.
  Future<void> refresh() async {
    final before = state.user;
    if (before == null) return;
    final session = _sessions;
    try {
      final user = await _auth.fetchCurrentUser();
      // Somebody else signed in, or a setting was changed, while this was on
      // its way. What it says is no longer true.
      if (isClosed ||
          session != _sessions ||
          state.user != before ||
          _changesUnderWay > 0) {
        return;
      }
      if (user == null) {
        await _auth.forget();
        emit(const AuthState.signedOut());
      } else {
        emit(AuthState.signedIn(user));
        await _auth.remember(user);
      }
    } on ApiException {
      // Offline. Carry on with the account as last seen.
    }
  }

  /// Changes account settings, showing them at once and undoing the change if
  /// the server refuses it.
  Future<void> updateSettings(Json changes) async {
    final user = state.user;
    if (user == null) return;
    final updated = user.withSettings(changes);
    emit(AuthState.signedIn(updated));
    _changesUnderWay++;
    var isRefused = false;
    try {
      await _users.updateUser(user.id, changes);
    } on ApiException {
      isRefused = true;
      if (state.user == updated) emit(AuthState.signedIn(user));
      rethrow;
    } finally {
      _changesUnderWay--;
      if (!isClosed && state.user?.id == user.id) {
        await _auth.remember(state.user!);
        // Later changes were made on top of the one that failed.
        if (isRefused && state.user != user) unawaited(refresh());
      }
    }
  }
}
