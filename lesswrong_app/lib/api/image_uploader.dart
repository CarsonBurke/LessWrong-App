import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:lesswrong_app/api/anonymous_image.dart';
import 'package:lesswrong_app/api/api_config.dart';
import 'package:lesswrong_app/api/api_exception.dart';
import 'package:lesswrong_app/api/json.dart';

/// Puts pictures where the site's own editor puts them, for posts to refer to.
class ImageUploader {
  ImageUploader({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  /// The most the image host accepts.
  static const int maxBytes = 10 * 1024 * 1024;

  static const _timeout = Duration(minutes: 3);

  /// Uploads a picture and returns its address. Gives up once [abort]
  /// completes.
  Future<String> upload(AnonymousImage image, {Future<void>? abort}) async {
    final stop = Completer<void>();
    void giveUp() {
      if (!stop.isCompleted) stop.complete();
    }

    unawaited(abort?.then((_) => giveUp()));
    final timer = Timer(_timeout, giveUp);
    // Goes to another company, so nothing here says whose it is. The name is
    // there because without one it would not count as a file.
    final request =
        http.AbortableMultipartRequest(
            'POST',
            ApiConfig.imageUpload,
            abortTrigger: stop.future,
          )
          ..headers['User-Agent'] = ApiConfig.userAgent
          ..fields['upload_preset'] = ApiConfig.imageUploadPreset
          ..files.add(
            http.MultipartFile.fromBytes(
              'file',
              image.bytes,
              filename: 'image',
            ),
          );
    final http.Response response;
    try {
      response = await http.Response.fromStream(await _client.send(request));
    } on Exception catch (error) {
      throw NetworkException('$error');
    } finally {
      timer.cancel();
    }

    Json? answer;
    try {
      if (jsonDecode(utf8.decode(response.bodyBytes))
          case final Map<String, dynamic> json) {
        answer = json;
      }
    } on FormatException {
      // Said something else, which the status will have to explain.
    }
    if (answer?.object('error')?.stringOrNull('message') case final message?) {
      throw RequestRejectedException(message);
    }
    if (response.statusCode != 200) {
      throw ServerException(
        response.statusCode,
        'HTTP ${response.statusCode}',
      );
    }
    final address = answer?.stringOrNull('secure_url');
    if (address == null) {
      throw const MalformedResponseException('No address for the image');
    }
    // What iPhones save, which few browsers show. The host converts on demand.
    return address.replaceFirst(RegExp(r'\.hei[cf]$'), '.jpg');
  }
}
