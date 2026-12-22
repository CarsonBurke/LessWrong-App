import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/content/model/content_document.dart';
import 'package:lesswrong_app/content/widgets/content_scope.dart';
import 'package:lesswrong_app/content/widgets/embed_view.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart' show WebViewWidget;
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

class _WebViews extends WebViewPlatform {
  late _Controller controller;
  late _Delegate delegate;

  @override
  PlatformWebViewController createPlatformWebViewController(
    PlatformWebViewControllerCreationParams params,
  ) => controller = _Controller(params);

  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(
    PlatformNavigationDelegateCreationParams params,
  ) => delegate = _Delegate(params);

  @override
  PlatformWebViewWidget createPlatformWebViewWidget(
    PlatformWebViewWidgetCreationParams params,
  ) => _View(params);
}

class _Controller extends PlatformWebViewController {
  _Controller(super.params) : super.implementation();

  final List<Uri> loaded = [];

  /// What the page says when asked how tall it is.
  Object height = 0;

  @override
  Future<Object> runJavaScriptReturningResult(String javaScript) async =>
      height;

  @override
  Future<void> setJavaScriptMode(JavaScriptMode mode) async {}

  @override
  Future<void> setPlatformNavigationDelegate(
    PlatformNavigationDelegate handler,
  ) async {}

  @override
  Future<void> loadRequest(LoadRequestParams params) async =>
      loaded.add(params.uri);
}

class _Delegate extends PlatformNavigationDelegate {
  _Delegate(super.params) : super.implementation();

  late NavigationRequestCallback request;
  late PageEventCallback finish;

  Future<NavigationDecision> goTo(
    String url, {
    bool isMainFrame = true,
  }) async => request(NavigationRequest(url: url, isMainFrame: isMainFrame));

  @override
  Future<void> setOnNavigationRequest(
    NavigationRequestCallback onNavigationRequest,
  ) async => request = onNavigationRequest;

  @override
  Future<void> setOnPageFinished(PageEventCallback onPageFinished) async =>
      finish = onPageFinished;
}

class _View extends PlatformWebViewWidget {
  _View(super.params) : super.implementation();

  @override
  Widget build(BuildContext context) =>
      const SizedBox.expand(child: ColoredBox(color: Colors.white));
}

void main() {
  late _WebViews views;
  late List<String> followed;

  setUp(() => WebViewPlatform.instance = views = _WebViews());

  Future<void> pump(WidgetTester tester, String url) {
    followed = [];
    return tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme: AppTheme.build(AppPalette.light),
        home: Scaffold(
          body: Builder(
            builder: (context) => ContentScope(
              document: ContentDocument.empty,
              theme: ContentTheme.of(context),
              onLinkTap: followed.add,
              child: EmbedView(EmbedBlock(url)),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('an embed stays where the reader agreed to', (tester) async {
    await pump(tester, 'https://embed.example/a');
    await tester.tap(find.byType(OutlinedButton));
    await tester.pumpAndSettle();
    final delegate = views.delegate;
    expect(views.controller.loaded.single.host, 'embed.example');

    // Moving to its proper address is part of loading.
    expect(
      await delegate.goTo('https://www.embed.example/a'),
      NavigationDecision.navigate,
    );
    delegate.finish('https://www.embed.example/a');
    expect(
      await delegate.goTo('https://www.embed.example/b'),
      NavigationDecision.navigate,
    );
    expect(
      await delegate.goTo('https://ads.example', isMainFrame: false),
      NavigationDecision.navigate,
    );
    for (final url in const [
      'https://elsewhere.example',
      'http://www.embed.example/b',
      'bank://pay',
    ]) {
      expect(await delegate.goTo(url), NavigationDecision.prevent);
    }
    expect(followed, isEmpty);

    await tester.tap(find.byType(WebViewWidget));
    expect(
      await delegate.goTo('https://elsewhere.example'),
      NavigationDecision.prevent,
    );
    expect(followed, ['https://elsewhere.example']);
  });

  testWidgets('an embed that is not secure does not load', (tester) async {
    await pump(tester, 'file:///data/a.html');
    final button = tester.widget<OutlinedButton>(find.byType(OutlinedButton));
    expect(button.onPressed, isNull);
  });

  testWidgets('an embed gets the room that its content needs', (tester) async {
    await pump(tester, 'https://embed.example/monthly-metrics');
    expect(find.text('Monthly metrics'), findsOneWidget);
    expect(find.text('embed.example'), findsOneWidget);
    await tester.tap(find.byType(OutlinedButton));
    await tester.pump();
    double height() => tester.getSize(find.byType(WebViewWidget)).height;
    final initial = height();

    views.controller.height = 160;
    views.delegate.finish('https://embed.example/monthly-metrics');
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect(height(), 160);

    // It had not finished drawing.
    views.controller.height = 900;
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(height(), greaterThan(initial));

    views.controller.height = 'null';
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(height(), greaterThan(initial));
    expect(tester.takeException(), isNull);
  });

  testWidgets('an embed that takes its height from its view keeps it', (
    tester,
  ) async {
    await pump(tester, 'https://embed.example/artifacts/metrics');
    expect(find.text('embed.example/artifacts/metrics'), findsOneWidget);
    await tester.tap(find.byType(OutlinedButton));
    await tester.pump();
    double height() => tester.getSize(find.byType(WebViewWidget)).height;
    final initial = height();

    views.controller.height = initial * 0.8;
    views.delegate.finish('https://embed.example/artifacts/metrics');
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect(height(), lessThan(initial));

    views.controller.height = initial * 0.64;
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(seconds: 3));
    expect(height(), initial);
  });
}
