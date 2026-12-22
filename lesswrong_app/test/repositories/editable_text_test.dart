import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:mocktail/mocktail.dart';

class _MockCachedApi extends Mock implements CachedApi {}

void main() {
  TextFormat formatOf(Object? data, {String type = 'lexical'}) =>
      EditableText.fromJson({
        'markdown': 'Text',
        'originalContents': {'type': type, 'data': data},
      }).format;

  group('what was written in the visual editor', () {
    test('can be edited here if Markdown can hold it', () {
      for (final html in [
        '',
        '<p>Plain</p>',
        '<p dir="ltr"><span style="white-space: pre-wrap;">Hi</span></p>',
        '<p><strong><em>Hi</em></strong><br>there</p>',
        '<p><a href="https://example.com" class="link">A link</a></p>',
        '<ul><li value="1">One<ul><li value="1">Two</li></ul></li></ul>',
        '<h2>Title</h2><blockquote><p>Said</p></blockquote><hr>',
      ]) {
        expect(formatOf(html), TextFormat.simpleRichText, reason: html);
      }
      expect(
        formatOf('<p>Old</p>', type: 'ckEditorMarkup'),
        TextFormat.simpleRichText,
      );
    });

    test('is left to the site otherwise', () {
      for (final html in [
        '<iframe src="https://www.youtube.com/embed/x"></iframe>',
        '<div data-elicit-id="x"></div>',
        '<figure><img src="x.png"><figcaption>Caption</figcaption></figure>',
        '<p>Is <ins>private</ins> <del>text</del></p>',
        '<table><tbody><tr><td>Cell</td></tr></tbody></table>',
        '<p style="text-align: center;">Centred</p>',
        '<p><u>Underlined</u> H<sub>2 a</sub></p>',
        '<p class="spoiler-v2">Snape</p>',
        '<p><span data-mention-id="u">Somebody</span></p>',
        '<ol start="3"><li>Three</li></ol>',
        // Would turn into maths.
        r'<p>From $5 to $10</p>',
        '<p>H~2~O ||hidden||</p>',
      ]) {
        expect(formatOf(html), TextFormat.richText, reason: html);
      }
    });

    test('is left to the site if there is no telling', () {
      expect(formatOf({'blocks': <Object>[]}), TextFormat.richText);
      expect(formatOf('{}', type: 'draftJS'), TextFormat.richText);
      expect(formatOf(null), TextFormat.richText);
    });
  });

  test('Markdown stays Markdown, and nothing is Markdown too', () {
    expect(formatOf(r'$x$', type: 'markdown'), TextFormat.markdown);
    expect(EditableText.fromJson(null).format, TextFormat.markdown);
  });

  group('a post being edited', () {
    const site = PostDraft(title: 'Title', markdown: 'Text', isDraft: false);

    test('is public or not as the site has it', () {
      final local = PostDraft.fromLocalJson(
        const PostDraft(title: 'Mine', markdown: 'Changed').toLocalJson(),
      );
      final merged = local.onTopOf(site);
      expect(merged.isDraft, isFalse);
      expect(merged.title, 'Mine');
      expect(merged.markdown, 'Changed');
      expect(
        const PostDraft(title: 'Title', markdown: 'Text').onTopOf(site),
        site.copyWith(linkUrl: ''),
      );
    });

    test('takes only what was changed from what the site had', () {
      const tag = TagBrief(id: 't', name: 'AI', slug: 'ai');
      final now = site.copyWith(
        linkUrl: 'https://a.b',
        tags: [tag],
        submitToFrontpage: false,
      );
      final local = site.copyWith(markdown: 'Changed');
      expect(local.onTopOf(now, base: site), now.copyWith(markdown: 'Changed'));
      expect(local.conflictsWith(now, base: site), isFalse);
      expect(
        local.conflictsWith(now.copyWith(markdown: 'Other'), base: site),
        isTrue,
      );
      expect(
        local.conflictsWith(now.copyWith(markdown: 'Changed'), base: site),
        isFalse,
        reason: 'the same change was made twice',
      );
      expect(
        site.copyWith(linkUrl: 'https://c.d').conflictsWith(now, base: site),
        isTrue,
      );
      final untagged = now.copyWith(tags: []);
      expect(untagged.onTopOf(now, base: now).tags, isEmpty);
    });

    test('is not taken for empty when the text is missing', () async {
      Future<PostDraft> fetch(Json post, {bool hasFailed = false}) {
        final api = LessWrongApi(
          client: MockClient(
            (_) async => Response(
              jsonEncode({
                'data': {
                  'post': {
                    'result': {'_id': 'p', 'title': 'Title', ...post},
                  },
                },
                if (hasFailed)
                  'errors': [
                    {'message': 'No contents'},
                  ],
              }),
              200,
              headers: {'content-type': 'application/json'},
            ),
          ),
        );
        return PostsRepository(
          api,
          _MockCachedApi(),
        ).fetchForEditing('p', userId: 'me');
      }

      final isFailure = throwsA(isA<ApiException>());
      await expectLater(fetch({'latest': null}, hasFailed: true), isFailure);
      await expectLater(fetch({'contents_latest': 'r'}), isFailure);
      expect((await fetch({})).markdown, isEmpty);
    });

    test('is sent without the text if that is what the site has', () {
      expect(site.toJson(from: site), isNot(contains('contents')));
      expect(site.toJson(), contains('contents'));
      expect(
        site.toJson(from: site.copyWith(hasPendingText: true)),
        contains('contents'),
        reason: 'the site would publish an older version',
      );
    });

    test('is a link post while it has a link, unless it is a question', () {
      expect(site.toJson()['postCategory'], 'post');
      expect(
        site.copyWith(linkUrl: 'https://a.b').toJson()['postCategory'],
        'linkpost',
      );
      expect(
        const PostDraft(isQuestion: true).toJson(),
        isNot(contains('postCategory')),
      );
    });
  });

  test('topics survive being kept on the device', () {
    const tag = TagBrief(id: 't', name: 'AI', slug: 'ai');
    const draft = PostDraft(title: 'A', tags: [tag], submitToFrontpage: false);
    expect(PostDraft.fromLocalJson(draft.toLocalJson()), draft);
  });
}
