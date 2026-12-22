import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/compose/insert_image.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockUploader extends Mock implements ImageUploader {}

class _Gallery extends ImagePickerPlatform {
  _Gallery(this.file);

  final XFile file;

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async => file;
}

void main() {
  late Completer<String> upload;
  late TextEditingController text;
  late GlobalKey<NavigatorState> navigator;

  setUp(() {
    registerFallbackValue(
      AnonymousImage(File('test/api/pictures/png.png').readAsBytesSync()),
    );
    final uploader = _MockUploader();
    when(
      () => uploader.upload(any(), abort: any(named: 'abort')),
    ).thenAnswer((_) => upload.future);
    getIt.registerSingleton<ImageUploader>(uploader);
    addTearDown(getIt.reset);
  });

  /// Opens an editor on a page of its own and picks the picture at [path].
  Future<void> pick(WidgetTester tester, String path) async {
    ImagePickerPlatform.instance = _Gallery(
      XFile.fromData(File(path).readAsBytesSync()),
    );
    upload = Completer();
    text = TextEditingController();
    addTearDown(text.dispose);
    navigator = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const SizedBox(),
      ),
    );
    navigator.currentState!
        .push(
          MaterialPageRoute<void>(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => insertImage(context, text),
                child: const Text('Editor'),
              ),
            ),
          ),
        )
        .ignore();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Editor'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('puts the picture in the text', (tester) async {
    await pick(tester, 'test/api/pictures/png.png');
    expect(find.text('Uploading image'), findsOneWidget);
    upload.complete('address');
    await tester.pumpAndSettle();
    expect(find.text('Uploading image'), findsNothing);
    expect(text.text, contains('![](address)'));
  });

  testWidgets('leaves the editor open when cancelled at the last moment', (
    tester,
  ) async {
    await pick(tester, 'test/api/pictures/png.png');
    await tester.tap(find.text('Cancel'));
    await tester.pump(const Duration(milliseconds: 10));
    upload.complete('address');
    await tester.pumpAndSettle();
    expect(find.text('Editor'), findsOneWidget);
    expect(text.text, isEmpty);
  });

  testWidgets('finishes underneath another page', (tester) async {
    await pick(tester, 'test/api/pictures/png.png');
    navigator.currentState!
        .push(MaterialPageRoute<void>(builder: (_) => const Text('Other')))
        .ignore();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    upload.complete('address');
    await tester.pumpAndSettle();
    expect(find.text('Other'), findsOneWidget);
    expect(text.text, contains('![](address)'));
  });

  testWidgets('says so when it cannot clean a picture', (tester) async {
    await pick(tester, 'pubspec.yaml');
    expect(find.textContaining("can't be uploaded"), findsOneWidget);
    expect(find.text('Uploading image'), findsNothing);
  });
}
