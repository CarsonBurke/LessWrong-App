import 'dart:convert';
import 'dart:io';

import 'package:gql/ast.dart';
import 'package:gql/language.dart' as gql;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lesswrong_app/api/api.dart';

/// Stands in for lesswrong.com, answering any request with made-up data of the
/// right shape.
///
/// The data errs on the side of being awkward: long names, long words, big
/// numbers and every kind of markup.
class FakeSite {
  FakeSite({this.overrides = const {}});

  /// Fixed values, by `Type.field`.
  final Map<String, Object?> overrides;

  static final Json _types = (jsonDecode(
    File('test/support/schema.json').readAsStringSync(),
  ) as Map).cast<String, dynamic>();

  static const _listLength = 4;

  /// Holds back every answer until it completes, if set.
  Future<void>? hold;

  /// The names of the operations asked for, in order.
  final List<String> requests = [];
  int _ids = 0;

  LessWrongApi api() => LessWrongApi(client: MockClient(_respond));

  Future<http.Response> _respond(http.Request request) async {
    final body = jsonDecode(request.body);
    await hold;
    return http.Response.bytes(
      utf8.encode(
        jsonEncode(body is List ? _search(body) : _execute(body as Map)),
      ),
      200,
      headers: {'content-type': 'application/json'},
    );
  }

  List<Json> _search(List<dynamic> queries) => [
    for (final _ in queries)
      {
        'nbHits': 1234,
        'hits': [
          for (final index in const [
            'posts',
            'comments',
            'tags',
            'users',
            'sequences',
          ])
            {
              '_index': '${index}_1',
              'objectID': _id(),
              '_id': _id(),
              for (final name in const [
                'title',
                'postTitle',
                'name',
                'displayName',
                'authorDisplayName',
                'slug',
                'postId',
                'plaintextDescription',
              ])
                name: _string(name),
              'baseScore': 1234,
              'karma': 123456,
              'postedAt': '2025-01-02T03:04:05.000Z',
              '_snippetResult': {
                for (final name in const ['body', 'bio', 'description'])
                  name: {'value': 'Some <em>matching</em> text'},
              },
            },
        ],
      },
  ];

  Json _execute(Map<dynamic, dynamic> body) {
    final definitions = gql.parseString(body['query'] as String).definitions;
    final operation = definitions.whereType<OperationDefinitionNode>().single;
    requests.add(operation.name?.value ?? '');
    final fragments = {
      for (final fragment in definitions.whereType<FragmentDefinitionNode>())
        fragment.name.value: fragment,
    };
    return {
      'data': _object(
        operation.type == OperationType.mutation ? 'Mutation' : 'Query',
        operation.selectionSet,
        fragments,
      ),
    };
  }

  Json _object(
    String type,
    SelectionSetNode selections,
    Map<String, FragmentDefinitionNode> fragments,
  ) {
    final fields = (_types[type] as Json).object('fields') ?? const {};
    final result = <String, dynamic>{};
    void collect(SelectionSetNode set) {
      for (final selection in set.selections) {
        switch (selection) {
          case FieldNode(name: NameNode(value: '__typename')):
            result['__typename'] = type;
          case final FieldNode field:
            final key = field.alias?.value ?? field.name.value;
            final value = _value(
              type,
              field.name.value,
              (fields[field.name.value] as List).first as String,
              field.selectionSet,
              fragments,
            );
            final existing = result[key];
            // The same object asked for in two places.
            result[key] = existing is Json && value is Json
                ? {...existing, ...value, '_id': existing['_id']}
                : value;
          case FragmentSpreadNode(:final name):
            collect(fragments[name.value]!.selectionSet);
          case InlineFragmentNode(:final selectionSet):
            collect(selectionSet);
        }
      }
    }

    collect(selections);
    return result;
  }

  Object? _value(
    String parent,
    String name,
    String declared,
    SelectionSetNode? selections,
    Map<String, FragmentDefinitionNode> fragments,
  ) {
    if (overrides.containsKey('$parent.$name')) {
      return overrides['$parent.$name'];
    }
    final type = declared.replaceAll('!', '');
    if (type.startsWith('[')) {
      final item = type.substring(1, type.length - 1);
      final items = [
        for (var index = 0; index < _listLength; index++)
          _value(parent, name, item, selections, fragments),
      ];
      return item == 'Comment' ? _threaded(items.cast<Json>()) : items;
    }
    final definition = _types[type] as Json;
    if (definition['values'] case final List<dynamic> values) {
      return values.first;
    }
    if (selections != null) return _object(type, selections, fragments);
    return switch (type) {
      'String' || 'ID' => _string(name),
      'Int' => _number(name),
      'Float' => _number(name).toDouble(),
      'Boolean' => _true.contains('$parent.$name'),
      'Date' => _unset.contains(name) ? null : _date(name),
      'JSON' => _json(name),
      _ => null,
    };
  }

  /// Makes each comment a reply to the one before it.
  List<Json> _threaded(List<Json> comments) {
    for (var index = 1; index < comments.length; index++) {
      if (comments[index].containsKey('parentCommentId')) {
        comments[index]['parentCommentId'] = comments[index - 1]['_id'];
      }
    }
    return comments;
  }

  String _id() => 'id${(_ids++).toString().padLeft(15, 'a')}';

  static const _true = {'GlossaryTerm.approved', 'JargonTerm.approved'};
  static const _unset = {'banned', 'deletedDate', 'curatedDate'};

  String? _string(String name) => switch (name) {
    '_id' || 'postId' || 'documentId' || 'userId' => _id(),
    'parentCommentId' || 'topLevelCommentId' || 'tagId' => null,
    'html' || 'htmlBio' => _html,
    'displayName' ||
    'authorDisplayName' ||
    'participantName' => 'Bartholomew Featherstonehaugh-Longfellow',
    'title' || 'postTitle' || 'term' =>
      'On the Unreasonable Effectiveness of Antidisestablishmentarianism in '
          'the Natural Sciences, and Other Stories',
    'name' || 'tagName' || 'shortName' => 'Forecasting & Prediction',
    'slug' || 'postSlug' || 'tagSlug' => 'some-slug',
    'votingSystem' => 'namesAttachedReactions',
    'myEditorAccess' => 'edit',
    'url' || 'website' || 'link' || 'joinEventLink' || 'audioUrl' =>
      'https://example.com/a/rather/long/address/that/does/not/break/anywhere',
    'imageUrl' ||
    'bannerImageId' ||
    'gridImageId' ||
    'spotlightImageId' => null,
    'currentUserVote' => 'smallUpvote',
    'message' || 'plaintextDescription' || 'plaintextMainText' =>
      'Somebody wrote something at some length, which needs several lines on '
          'a phone and is cut off in most places that show it.',
    'type' || 'notificationType' => 'newReply',
    'location' => '1 Infinite Improbability Drive, Llanfairpwllgwyngyll',
    _ => 'Some $name',
  };

  static int _number(String name) => switch (name) {
    'karma' || 'afKarma' => 123456,
    'baseScore' || 'voteCount' => 1234,
    'durationMs' => 3723000,
    'year' => 2023,
    _ => 23,
  };

  static String _date(String name) =>
      name == 'startTime' || name == 'endTime' || name == 'nextBatchDate'
      ? '2031-02-03T04:05:06.000Z'
      : '2025-01-02T03:04:05.000Z';

  static Object? _json(String name) => switch (name) {
    'extendedScore' => {
      'approvalVoteCount': 1234,
      'agreement': -123,
      'agreementVoteCount': 45,
      'reacts': {
        for (final name in const ['agree', 'insightful', 'crux', 'typo'])
          name: [
            for (var user = 0; user < 12; user++)
              {
                'userId': 'reactor$user',
                'displayName': 'Bartholomew Featherstonehaugh-Longfellow',
                'reactType': 'created',
                if (name == 'typo') 'quotes': ['ordinary paragraph'],
              },
          ],
      },
    },
    _ => null,
  };

  static const _html = r'''
<h2 id="start">Heading that is long enough to need more than one line</h2>
<p>An ordinary paragraph with <b>bold</b>, <a href="/posts/abc">a link</a>,
<code>a_very_long_identifier_that_does_not_break_anywhere_at_all()</code>, x<sup>2</sup>
and <span class="math-tex">\(\frac{a}{b}\)</span>.<span class="footnote-reference" data-footnote-reference="" data-footnote-id="n1"><sup><a href="#fnn1">[1]</a></sup></span></p>
<blockquote><p>Quoted</p><blockquote><p>Twice</p></blockquote></blockquote>
<ul><li>One<ul><li>Two<ul><li>Three<ul><li>Four, which is rather deep</li></ul></li></ul></li></ul></li></ul>
<pre><code>a line of code that is much wider than any phone would ever be, whatever way it is held</code></pre>
<figure class="table"><table><tr><th>First column</th><th>Second</th><th>Third</th><th>Fourth</th></tr><tr><td>1</td><td>2</td><td>3</td><td>Antidisestablishmentarianism</td></tr></table></figure>
<p><span class="math-tex">\[\sum_{i=0}^{n} a_i x^i + \int_0^\infty e^{-x^2} dx + \prod_{k=1}^{m} (1 + b_k) = 0\]</span></p>
<div class="spoilers"><p>A secret</p></div>
<details class="detailsBlock"><summary class="detailsBlockTitle">A section that is folded away until somebody opens it</summary><div class="detailsBlockContent"><p>Inside</p></div></details>
<div class="llm-content-block" data-model-name="Some model"><p>Generated</p></div>
<hr>
<ol class="footnotes" data-footnote-section=""><li class="footnote-item" id="fnn1"><p>A note</p></li></ol>
''';
}
