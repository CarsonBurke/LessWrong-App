import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/widgets/retry_when_online.dart';

import '../support/app_harness.dart';

void main() {
  late StreamController<List<String>> changes;
  late int retries;

  setUp(() {
    changes = StreamController.broadcast();
    addTearDown(changes.close);
    retries = 0;
  });

  Future<void> fail(
    WidgetTester tester,
    ApiException error, {
    required List<String> connections,
  }) async {
    tester.connectivity(connections, changes: changes.stream);
    await tester.pumpWidget(
      RetryWhenOnline(
        error: error,
        onRetry: () => retries++,
        child: const SizedBox(),
      ),
    );
    await tester.pump();
  }

  Future<void> change(WidgetTester tester, List<String> connections) async {
    changes.add(connections);
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
  }

  testWidgets('tries again once when the connection returns', (tester) async {
    await fail(tester, const NetworkException(''), connections: ['none']);
    await change(tester, ['none']);
    expect(retries, 0);
    await change(tester, ['wifi']);
    await change(tester, ['wifi', 'vpn']);
    expect(retries, 1);
  });

  testWidgets('leaves it if the connection was never gone', (tester) async {
    await fail(tester, const NetworkException(''), connections: ['wifi']);
    // The first event on Android says what is already the case.
    await change(tester, ['wifi']);
    expect(retries, 0);
  });

  testWidgets('tries again when the reader returns to the app', (tester) async {
    Future<void> leaveAndReturn() async {
      [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ].forEach(tester.binding.handleAppLifecycleStateChanged);
      await tester.pump();
    }

    await fail(tester, const NetworkException(''), connections: ['wifi']);
    await leaveAndReturn();
    expect(retries, 1);
    await fail(tester, const NotFoundException(), connections: ['wifi']);
    await leaveAndReturn();
    expect(retries, 1, reason: 'it is not about the connection');
  });
}
