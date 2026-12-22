import 'dart:async';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/compose/markdown_field.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// Lets the writer choose a picture, uploads it and puts it in the text.
Future<void> insertImage(
  BuildContext context,
  TextEditingController controller,
) async {
  final l10n = context.l10n;
  final Uint8List bytes;
  try {
    // As it is, since scaling would stop animations.
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      requestFullMetadata: false,
    );
    if (file == null) return;
    if (await file.length() > ImageUploader.maxBytes) {
      if (context.mounted) context.showMessage(l10n.imageTooLarge);
      return;
    }
    bytes = await file.readAsBytes();
  } on Exception {
    if (context.mounted) context.showMessage(l10n.imagePickFailed);
    return;
  }
  if (!context.mounted) return;
  final AnonymousImage image;
  try {
    image = AnonymousImage(bytes);
  } on FormatException {
    return context.showMessage(l10n.imageUnsupported);
  }
  final address = await showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _UploadDialog(image),
  );
  if (address != null) controller.insertImageAt(address);
}

/// Shows that an upload is under way. Closes with the image's address.
class _UploadDialog extends StatefulWidget {
  const _UploadDialog(this.image);

  final AnonymousImage image;

  @override
  State<_UploadDialog> createState() => _UploadDialogState();
}

class _UploadDialogState extends State<_UploadDialog> {
  final _abort = Completer<void>();
  ApiException? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_upload());
  }

  Future<void> _upload() async {
    setState(() => _error = null);
    try {
      final address = await getIt<ImageUploader>().upload(
        widget.image,
        abort: _abort.future,
      );
      if (!mounted) return;
      // Not a plain pop: this may be on its way out already, or have another
      // page on top of it.
      final route = ModalRoute.of(context)! as DialogRoute<String>;
      if (route.isActive) Navigator.of(context).removeRoute(route, address);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  void dispose() {
    _abort.complete();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final error = _error;
    return AlertDialog(
      title: Text(l10n.imageUploading),
      content: error == null
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
              child: LinearProgressIndicator(),
            )
          : Text(error.localizedMessage(l10n)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        if (error != null && error.isRetryable)
          FilledButton(onPressed: _upload, child: Text(l10n.retry)),
      ],
    );
  }
}
