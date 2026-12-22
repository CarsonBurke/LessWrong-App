import 'dart:async';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/models/models.dart';

/// The site's own narration of posts, which it makes as people listen.
class NarrationsRepository {
  NarrationsRepository(this._api, this._cached, this._files);

  final LessWrongApi _api;
  final CachedApi _cached;
  final BaseCacheManager _files;

  /// What a post says may have to be worked out first: pictures described,
  /// formulas put into words.
  static const _patience = Duration(minutes: 2);

  /// Only the site's administrators may ask for another.
  static const _model = 'eleven_v4_turbo';

  Future<List<NarrationVoice>>? _voices;

  /// The voices on offer. The first is what the site uses if nobody chooses.
  Future<List<NarrationVoice>> voices() => _voices ??= _fetchVoices();

  Future<List<NarrationVoice>> _fetchVoices() async {
    List<NarrationVoice>? voices;
    try {
      await for (final snapshot in _cached.watch(
        GraphqlQuery('''
query NarrationVoices {
  narrationOptions { voices { ${NarrationVoice.fields} } }
}'''),
      )) {
        voices = [
          for (final json
              in snapshot.data.object('narrationOptions')?.objects('voices') ??
                  const <Json>[])
            NarrationVoice.fromJson(json),
        ];
      }
    } on ApiException {
      _voices = null;
      if (voices == null) rethrow;
    }
    return voices ?? const [];
  }

  /// What the narration of a post says. The site refuses posts it does not
  /// narrate, such as events.
  Future<NarrationScript> prepare(String postId) async {
    final data = await _api.mutate(
      '''
mutation PrepareNarration(\$postId: String!) {
  prepareNarration(postId: \$postId) {
    _id scriptUrl segments { segmentIndex ${NarrationPart.fields} }
  }
}''',
      variables: {'postId': postId},
      requiresSignIn: false,
      timeout: _patience,
    );
    final json = data.requiredObject('prepareNarration');
    final script = await _api.fetchFile(json.string('scriptUrl'));
    final parts = json.objects('segments')
      ..sort(
        (a, b) =>
            a.integer('segmentIndex').compareTo(b.integer('segmentIndex')),
      );
    if (parts.isEmpty) {
      throw const MalformedResponseException('A narration without parts');
    }
    return NarrationScript(
      id: json.string('_id'),
      blocks: script.objects('blocks').map(NarratedBlock.fromJson).toList(),
      parts: parts.map(NarrationPart.fromJson).toList(),
    );
  }

  /// The parts of a narration that somebody has listened to before.
  Future<List<NarrationAudio>> existing(
    String scriptId,
    String voiceId,
  ) async {
    final data = await _api.query(
      '''
query NarrationAudios(\$id: String!, \$voice: NarrationVoiceChoiceInput!) {
  narrationSegmentAudios(narrationScriptId: \$id, voice: \$voice) {
    ${NarrationAudio.fields}
  }
}''',
      variables: {'id': scriptId, 'voice': _choice(voiceId)},
    );
    return data
        .objects('narrationSegmentAudios')
        .map(NarrationAudio.fromJson)
        .toList();
  }

  /// Has a part read out, which costs the site money the first time: ask only
  /// for what is about to be heard.
  Future<NarrationAudio> generate(String partId, String voiceId) async {
    final data = await _api.mutate(
      '''
mutation NarratePart(\$id: String!, \$voice: NarrationVoiceChoiceInput!) {
  generateNarrationSegmentAudio(narrationSegmentId: \$id, voice: \$voice) {
    ${NarrationAudio.fields}
  }
}''',
      variables: {'id': partId, 'voice': _choice(voiceId)},
      requiresSignIn: false,
      timeout: _patience,
    );
    return NarrationAudio.fromJson(
      data.requiredObject('generateNarrationSegmentAudio'),
    );
  }

  Future<List<BlockTiming>> timings(NarrationAudio audio) async {
    final json = await _api.fetchFile(audio.timingsUrl);
    return json.objects('blocks').map(BlockTiming.fromJson).toList();
  }

  /// Where to play [audio] from without waiting for all of it.
  Future<Uri> locate(NarrationAudio audio) async {
    final kept = await _files.getFileFromCache(audio.audioUrl);
    return kept?.file.uri ?? Uri.parse(audio.audioUrl);
  }

  /// Gets all of [audio] onto the device, so that it can be heard whatever
  /// becomes of the connection.
  Future<Uri> download(NarrationAudio audio) async {
    try {
      final file = await _files
          .getSingleFile(
            audio.audioUrl,
            headers: {'User-Agent': ApiConfig.userAgent},
          )
          .timeout(_patience);
      return file.uri;
    } on Exception catch (error) {
      throw NetworkException('$error');
    }
  }

  static Json _choice(String voiceId) => {
    'voiceId': voiceId,
    'modelId': _model,
  };
}
