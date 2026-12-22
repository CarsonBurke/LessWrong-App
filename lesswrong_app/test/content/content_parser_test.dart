import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/content/content_parser.dart';
import 'package:lesswrong_app/content/model/content_document.dart';

void main() {
  List<ContentBlock> parse(String html) => ContentParser.parse(html).blocks;
  List<Inline> runs(String html) =>
      (parse(html).single as ParagraphBlock).flow.runs;

  test('unwraps containers so that long posts stay lazily built', () {
    final blocks = parse('<div><div><p>One</p><p>Two</p></div>Three</div>');
    expect(blocks, hasLength(3));
    expect((blocks[2] as ParagraphBlock).flow.plainText, 'Three');
  });

  test('collapses white space like a browser, but keeps line breaks', () {
    expect(
      ContentParser.parse('<p>  a \n b<b> c</b> <br> d&nbsp;&nbsp;e </p>')
          .plainText,
      'a b c \nd\u00a0\u00a0e',
    );
  });

  test('combines nested formatting and links', () {
    final run =
        runs(
              '<p><a href="/x"><em>a<strong>b</strong></em></a></p>',
            )[1]
            as TextRun;
    expect(run.text, 'b');
    expect(run.href, '/x');
    expect(run.marks.has(TextMarks.bold), isTrue);
    expect(run.marks.has(TextMarks.italic), isTrue);
    expect(run.marks.has(TextMarks.strike), isFalse);
  });

  test('keeps the text of elements it does not know', () {
    expect(ContentParser.parse('<p>a <blink>b</blink></p>').plainText, 'a b');
    expect(ContentParser.parse('<p>a<script>b</script></p>').plainText, 'a');
  });

  test('keeps text that is directly in a list', () {
    final document = ContentParser.parse(
      '<ol>Before<li>One</li> And <em>more</em><li>Two</li><p>End</p></ol>',
    );
    expect((document.blocks.single as ListBlock).items, hasLength(3));
    expect(document.plainText, 'Before\n\nOne\n\nAnd more\n\nTwo\n\nEnd');
  });

  group('footnotes', () {
    test('that are ordinary paragraphs stay in the text', () {
      final document = ContentParser.parse('''
<p>Claim<sup><a href="#fn1x8" id="fn1x8-bk">1</a></sup></p>
<div class="footnotes">
  <p><sup><a href="#fn1x8-bk" id="fn1x8">1</a></sup>Source</p>
  <p>Another</p>
</div>''');
      expect(document.plainText, contains('Source'));
      expect(document.blockAt('fn1x8'), 1);
      expect(document.blocks, hasLength(3));
    });

    test('from older markdown', () {
      final document = ContentParser.parse('''
<p>Claim<sup id="fnref:a"><a class="footnote-ref" href="#fn:a">1</a></sup></p>
<div class="footnote"><hr><ol><li id="fn:a"><p>Source</p></li></ol></div>''');
      expect(document.footnotes.keys, ['a']);
      expect(document.blocks, hasLength(1));
    });

    test('from the current editor', () {
      final document = ContentParser.parse('''
<p>Claim<span class="footnote-reference" data-footnote-reference=""
  data-footnote-id="abc" id="fnrefabc"><sup><a href="#fnabc">[1]</a></sup></span></p>
<ol class="footnote-section footnotes" data-footnote-section="">
  <li class="footnote-item" id="fnabc" data-footnote-index="1">
    <span class="footnote-back-link"><a href="#fnrefabc">^</a></span>
    <div class="footnote-content"><p>Source</p></div>
  </li>
</ol>''');
      final reference =
          (document.blocks.single as ParagraphBlock).flow.runs.last
              as FootnoteRun;
      expect(reference.label, '1');
      final note = document.footnotes[reference.id]!;
      expect((note.children.single as ParagraphBlock).flow.plainText, 'Source');
      expect(
        document.plainText,
        isNot(contains('Source')),
        reason: 'notes are not part of the running text',
      );
    });

    test('from markdown', () {
      final document = ContentParser.parse('''
<p>Claim<sup class="footnote-ref"><a href="#fn-1-x" id="fnref-1-x">[1]</a></sup></p>
<hr class="footnotes-sep">
<section class="footnotes"><ol class="footnotes-list">
<li id="fn-1-x" class="footnote-item"><p>Source <a href="#fnref-1-x" class="footnote-backref">back</a></p></li>
</ol></section>''');
      final reference =
          (document.blocks.first as ParagraphBlock).flow.runs.last
              as FootnoteRun;
      expect(
        (document.footnotes[reference.id]!.children.single as ParagraphBlock)
            .flow
            .plainText,
        'Source',
      );
    });
  });

  group('mathematics', () {
    test('is recovered from rendered MathJax', () {
      final run =
          runs(
                '<p>So <span class="mjpage"><span class="mjx-chtml">'
                '<span class="mjx-math" aria-label="x^2">junk</span></span></span></p>',
              ).last
              as MathRun;
      expect(run.tex, 'x^2');
    });

    test('is recovered from its delimiters', () {
      expect(
        (runs(r'<p><span class="math-tex">\(a+b\)</span></p>').single
                as MathRun)
            .tex,
        'a+b',
      );
      expect(
        (parse(r'<p><span class="math-tex">\[a+b\]</span></p>').single
                as MathBlock)
            .tex,
        'a+b',
      );
    });

    test('left empty is nothing, but what cannot be read is reported', () {
      final empty = runs(
        '<p>So <span class="mjpage"><span class="mjx-chtml">'
        '<span class="mjx-math" aria-label=""></span></span></span>it is</p>',
      );
      expect(empty, everyElement(isA<TextRun>()));

      final glyphs = runs(
        '<p>So <mjx-container><mjx-math><mjx-c class="mjx-c1D465"></mjx-c>'
        '</mjx-math></mjx-container></p>',
      );
      expect((glyphs.last as MathRun).tex, isEmpty);
    });

    test('set on its own line splits the paragraph around it', () {
      expect(
        parse(
          '<p>before <span class="mjpage mjpage__block">'
          '<span aria-label="E=mc^2"></span></span> after</p>',
        ),
        [isA<ParagraphBlock>(), isA<MathBlock>(), isA<ParagraphBlock>()],
      );
    });
  });

  test('neighbouring spoilers are one spoiler', () {
    final blocks = parse(
      '<div class="spoilers"><p>a</p></div><div class="spoilers"><p>b</p></div>'
      '<p>c</p>',
    );
    // Each arrives as a top-level node of its own.
    expect(blocks.whereType<SpoilerBlock>(), isNotEmpty);
    expect(blocks.last, isA<ParagraphBlock>());
    final quoted =
        parse(
              '<blockquote><p class="spoiler">a</p><p class="spoiler">b</p></blockquote>',
            ).single
            as QuoteBlock;
    expect((quoted.children.single as SpoilerBlock).children, hasLength(2));
  });

  test('lists keep nested lists with the item before them', () {
    final list =
        parse(
              '<ol start="3"><li>a<ul><li>b</li></ul></li><ul><li>c</li></ul>'
              '<li><ul><li>d</li></ul></li></ol>',
            ).single
            as ListBlock;
    expect(list.isOrdered, isTrue);
    expect(list.start, 3);
    expect(list.items, hasLength(1));
    expect(list.items.single.whereType<ListBlock>(), hasLength(3));
  });

  group('images', () {
    test('in figures carry their caption, width and shape', () {
      final image =
          parse(
                '<figure style="width:50%"><img src="//host/a.png" width="200" '
                'height="100" alt="Alt"><figcaption>A <i>cap</i></figcaption></figure>',
              ).single
              as ImageBlock;
      expect(image.url, 'https://host/a.png');
      expect(image.alt, 'Alt');
      expect(image.caption!.plainText, 'A cap');
      expect(image.widthFactor, 0.5);
      expect(image.aspectRatio, 2);
    });

    test('are inline when tiny and blocks otherwise', () {
      expect(
        runs('<p>a <img src="https://h/e.png" height="16"></p>').last,
        isA<ImageRun>(),
      );
      expect(
        parse('<p>a <img src="https://h/e.png"> b</p>'),
        [isA<ParagraphBlock>(), isA<ImageBlock>(), isA<ParagraphBlock>()],
      );
    });

    test('are never fetched in the clear', () {
      expect(
        (parse('<img src="http://h/a.png">').single as ImageBlock).url,
        'https://h/a.png',
      );
    });
  });

  test('tables know their headers, spans and nothing of nested tables', () {
    final table =
        parse(
              '<figure class="table"><table><tbody>'
              '<tr><th colspan="2">H</th></tr>'
              '<tr><td>a</td><td><table><tr><td>inner</td></tr></table></td></tr>'
              '</tbody></table></figure>',
            ).single
            as TableBlock;
    expect(table.rows, hasLength(2));
    expect(table.rows.first.single.isHeader, isTrue);
    expect(table.rows.first.single.columnSpan, 2);
    expect(table.rows.last.last.children.single, isA<TableBlock>());
  });

  test('code keeps its white space', () {
    expect(
      (parse('<pre><code>if a:<br>  b\n</code></pre>').single as CodeBlock)
          .code,
      'if a:\n  b',
    );
  });

  test('sections, dialogues, model text and embeds', () {
    final blocks = parse('''
<details class="detailsBlock" open><summary class="detailsBlockTitle">T</summary>
  <div class="detailsBlockContent"><p>in</p></div></details>
<section class="dialogue-message ContentStyles-debateResponseBody" display-name="Ada">
  <section class="dialogue-message-header"><b>Ada</b></section><p>Hi</p></section>
<div class="llm-content-block" data-model-name="Some model"><p>beep</p></div>
<figure class="media"><div data-oembed-url="https://youtu.be/xyz"></div></figure>
<div class="metaculus-preview" data-metaculus-id="1"><iframe src="https://www.metaculus.com/q/1"></iframe></div>
''');
    final details = blocks[0] as DetailsBlock;
    expect(details.title.plainText, 'T');
    expect(details.isOpen, isTrue);
    expect(details.children, hasLength(1));
    final turn = blocks[1] as DialogueBlock;
    expect(turn.speaker, 'Ada');
    expect(turn.children, hasLength(1));
    expect((blocks[2] as ModelTextBlock).model, 'Some model');
    expect((blocks[3] as EmbedBlock).youtubeId, 'xyz');
    expect((blocks[4] as EmbedBlock).url, 'https://www.metaculus.com/q/1');
  });

  group('contents', () {
    test('number levels from the highest one in use', () {
      final document = ContentParser.parse(
        '<p>Intro</p><h2>A</h2><h4>B</h4><p><strong>C</strong></p>',
      );
      expect(document.headings, const [
        ContentHeading(title: 'A', level: 0, block: 1),
        ContentHeading(title: 'B', level: 1, block: 2),
        ContentHeading(title: 'C', level: 2, block: 3),
      ]);
    });

    test('anchors lead to the block they are in', () {
      final document = ContentParser.parse(
        '<p>a</p><p>b <a id="here"></a></p><p>c</p><div id="end"></div>',
      );
      expect(document.anchors['here'], 1);
      expect(document.anchors['end'], 2);
    });
  });

  test('every flow knows its index and its block', () {
    final document = ContentParser.parse(
      '<p>a</p><blockquote><p>b</p><p>c</p></blockquote>'
      '<table><tr><td>d</td></tr></table><p>e</p>',
    );
    for (final (index, entry) in document.flows.indexed) {
      expect(entry.flow.index, index);
    }
    expect(document.flows.map((entry) => entry.block), [0, 1, 1, 2, 3]);
  });

  test('survives nothing and nonsense', () {
    for (final html in ['', ' ', '<', '</p>', '<ul></ul>', '<table></table>']) {
      expect(() => ContentParser.parse(html), returnsNormally, reason: html);
    }
  });

  test('parsing off the main isolate gives the same result', () async {
    final html = '<p>${'word ' * 10}</p>' * 600;
    final document = await ContentParser.parseAsync(html);
    expect(document.blocks, hasLength(600));
  });

  group('sections', () {
    test('are found by the ids the site gives headings', () {
      final document = ContentParser.parse(
        "<h1>What's new?</h1><p>a</p><h2>AI</h2><p>b</p><h2>AI</h2>"
        '<h2>Comments</h2><h2>comments</h2>',
      );
      expect(document.blockAt('What_s_new_'), 0);
      expect(document.blockAt('AI'), 2);
      expect(document.blockAt('AI1'), 4);
      expect(document.blockAt('Comments'), 5);
      expect(document.blockAt('comments1'), 6);
    });

    test('can be named by the author', () {
      final document = ContentParser.parse(
        '<p>a</p><h2 data-internal-id="part-two">Two</h2>'
        '<p><a name="100%"></a>b</p>',
      );
      expect(document.blockAt('part-two'), 1);
      expect(document.blockAt('part%2Dtwo'), 1);
      expect(document.blockAt('100%'), 2);
      expect(document.blockAt('elsewhere'), isNull);
    });
  });

  test('recognises what the site draws with scripts of its own', () {
    final blocks = parse(
      '<div class="iframe-widget" data-iframe-widget-id="w1"></div>'
      '<div class="elicit-binary-prediction" data-elicit-id="q1">'
      '<div>Loading</div></div>'
      '<a class="ck-cta-button" data-href="https://example.com">Go</a>'
      '<svg viewBox="0 0 1 1"><path d="M0 0"/></svg>',
    );
    expect((blocks[0] as WidgetBlock).id, 'w1');
    expect((blocks[1] as PredictionBlock).questionId, 'q1');
    expect((blocks[2] as ButtonBlock).href, 'https://example.com');
    expect((blocks[3] as DrawingBlock).svg, contains('<path'));
    expect(blocks, hasLength(4));
  });

  test('lists the winners of a review', () {
    final table =
        parse(
              '<div class="review-results-table" data-review-results="'
              '{&quot;year&quot;:2023,&quot;results&quot;:[{&quot;rank&quot;:1,'
              '&quot;title&quot;:&quot;A post&quot;,'
              '&quot;postUrl&quot;:&quot;/posts/x&quot;,'
              '&quot;authorName&quot;:&quot;Ann&quot;,'
              '&quot;coauthorNames&quot;:[&quot;Bo&quot;]}]}"></div>',
            ).single
            as TableBlock;
    final title = (table.rows.single[1].children.single as ParagraphBlock).flow;
    expect(title.plainText, 'A post  Ann, Bo');
    expect(title.runs.first.href, '/posts/x');
    expect(
      parse('<div data-review-results="{">Winners</div>').single,
      isA<ParagraphBlock>(),
    );
  });

  test('turns the answers of the guide to Bayes into links', () {
    final blocks = parse('''
<div class="arb-custom-script-1zq"><p>Which case fits you best?</p>
<ul>
<li><p>The <em>basics</em>.</p>
<ul><li>-wants: <a href="/w/bayes-rule-and-its-different-forms">Forms</a>,<a href="/w/bayes-rule-and-its-implications">Implications</a></li></ul></li>
<li><p>Everything!</p>
<ul><li>wants: <a href="/w/bayes-rule-and-its-different-forms">Forms</a>,<a href="/w/bayes-rule-and-its-implications">Implications</a></li></ul></li>
<li><p>Quick</p>
<ul><li>wants: <a href="/w/bayes-rule-and-its-different-forms">Forms</a></li>
<li>-wants: <a href="/w/bayes-rule-and-its-implications">Implications</a></li></ul></li>
</ul></div>''');
    final list = blocks[1] as ListBlock;
    final answers = [
      for (final item in list.items) (item.single as ParagraphBlock).flow,
    ];
    expect(
      answers.map((flow) => flow.plainText),
      ['The basics.', 'Everything!', 'Quick'],
    );
    expect(answers.map((flow) => flow.runs.first.href), [
      '/w/62c',
      '/w/61b',
      '/w/bayes-rule?lens=high-speed-intro-to-bayes-s-rule',
    ]);
  });

  test('names embeds after their address where it says something', () {
    String name(String url) => EmbedBlock(url).name;
    expect(
      name('https://manifold.markets/embed/Someone/will-it-rain-in-2027'),
      'Will it rain in 2027',
    );
    expect(name('https://charts.example/lw_monthly-metrics/'), isNotEmpty);
    for (final url in const [
      'https://charts.example/embed/1234',
      'https://charts.example/a/3f2a-99bc-12de',
      'https://charts.example',
    ]) {
      expect(name(url), isEmpty, reason: url);
    }
    expect(const EmbedBlock('https://a.example/b-c', title: 'T').name, 'T');
  });
}
