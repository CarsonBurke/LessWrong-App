import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/auth/cubit/auth_cubit.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/subscriptions/widgets/follow_button.dart';
import 'package:lesswrong_app/voting/interactions_cubit.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../support/app_harness.dart';

class _MockAuth extends Mock implements AuthRepository {}

class _MockUsers extends Mock implements UsersRepository {}

class _MockVotes extends Mock implements VotesRepository {}

class _MockPosts extends Mock implements PostsRepository {}

class _MockSubscriptions extends Mock implements SubscriptionsRepository {}

void main() {
  testWidgets('knows what is followed though rebuilt while finding out', (
    tester,
  ) async {
    final subscription = SubscriptionKind.userPosts.to('ada');
    final subscriptions = _MockSubscriptions();
    final answer = Completer<Map<Subscription, bool>>();
    when(
      () => subscriptions.fetch(any(), userId: any(named: 'userId')),
    ).thenAnswer((_) => answer.future);
    getIt.registerSingleton<SubscriptionsRepository>(subscriptions);
    addTearDown(getIt.reset);

    Widget app() => MultiBlocProvider(
      providers: [
        BlocProvider(
          create: (_) =>
              AuthCubit(_MockAuth(), _MockUsers(), initialUser: testUser),
        ),
        BlocProvider(
          create: (_) =>
              InteractionsCubit(_MockVotes(), _MockPosts(), subscriptions),
        ),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: FollowButton(subscription),
      ),
    );
    await tester.pumpWidget(app());
    // Until it is known, a tap could do the opposite of what it says.
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await tester.pumpWidget(app());
    answer.complete({subscription: true});
    await tester.pumpAndSettle();
    expect(find.text('Following'), findsOneWidget);
    verify(
      () => subscriptions.fetch(any(), userId: any(named: 'userId')),
    ).called(1);
  });
}
