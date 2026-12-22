import 'dart:async';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lesswrong_app/api/api.dart';

void main() {
  final picture = AnonymousImage(
    File('test/api/pictures/png.png').readAsBytesSync(),
  );

  Future<String> upload(
    http.Response response, {
    void Function(http.Request request)? onRequest,
  }) => ImageUploader(
    client: MockClient((request) async {
      onRequest?.call(request);
      return response;
    }),
  ).upload(picture);

  test('sends the picture and nothing about the account', () async {
    late http.Request request;
    final address = await upload(
      http.Response('{"secure_url": "https://example.com/cat.png"}', 200),
      onRequest: (sent) => request = sent,
    );
    expect(address, 'https://example.com/cat.png');
    expect(request.url, ApiConfig.imageUpload);
    expect(request.headers.keys, isNot(contains('loginToken')));
    final body = String.fromCharCodes(request.bodyBytes);
    expect(body, contains(String.fromCharCodes(picture.bytes)));
    expect(body, contains(ApiConfig.imageUploadPreset));
  });

  test('gives up when told to, or when it takes too long', () {
    // Never answers.
    final uploader = ImageUploader(
      client: MockClient.streaming((request, _) async {
        await (request as http.Abortable).abortTrigger;
        throw http.RequestAbortedException(request.url);
      }),
    );
    fakeAsync((async) {
      final abort = Completer<void>();
      Object? stopped;
      Object? stalled;
      uploader
          .upload(picture, abort: abort.future)
          .then<void>((_) {}, onError: (Object error) => stopped = error)
          .ignore();
      uploader
          .upload(picture)
          .then<void>((_) {}, onError: (Object error) => stalled = error)
          .ignore();
      async.elapse(const Duration(minutes: 1));
      expect(stopped, isNull);
      abort.complete();
      async.flushMicrotasks();
      expect(stopped, isA<NetworkException>());
      expect(stalled, isNull);
      async.elapse(const Duration(minutes: 3));
      expect(stalled, isA<NetworkException>());
      expect(async.pendingTimers, isEmpty);
    });
  });

  test('asks for a format that browsers show', () async {
    expect(
      await upload(
        http.Response('{"secure_url": "https://example.com/a.heic"}', 200),
      ),
      'https://example.com/a.jpg',
    );
  });

  test('passes on why a picture was refused', () {
    expect(
      upload(http.Response('{"error": {"message": "Too big"}}', 400)),
      throwsA(
        isA<RequestRejectedException>().having(
          (error) => error.message,
          'message',
          'Too big',
        ),
      ),
    );
    expect(
      upload(http.Response('<html>', 502)),
      throwsA(isA<ServerException>()),
    );
    expect(
      upload(http.Response('{}', 200)),
      throwsA(isA<MalformedResponseException>()),
    );
  });
}
