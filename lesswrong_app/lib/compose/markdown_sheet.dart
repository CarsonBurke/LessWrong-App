import 'dart:async';

import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/auth/require_account.dart';
import 'package:lesswrong_app/compose/markdown_field.dart';
import 'package:lesswrong_app/compose/widgets/edit_notices.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/storage/storage.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart' hide EditableText;

/// Writes something of moderate length, in a sheet over what it is about.
///
/// Closes with what [send] returned. Text that was not sent is kept under
/// [draftKey] for next time.
class MarkdownSheet<T> extends StatefulWidget {
  const MarkdownSheet({
    required this.title,
    required this.action,
    required this.draftKey,
    required this.send,
    this.load,
    this.sitePage,
    this.quote,
    this.header,
    this.canBeEmpty = false,
    super.key,
  }) : assert(
         load == null || sitePage != null,
         'What can be edited here may have to be edited on the site',
       );

  final String title;

  /// Label of the button that sends.
  final String action;
  final DraftKey draftKey;
  final Future<T> Function(String markdown) send;

  /// Fetches the current text when editing. Without it, the sheet starts
  /// empty.
  final Future<EditableText> Function()? load;

  /// Where the site has an editor for the same, for what Markdown cannot hold.
  final Uri? sitePage;

  /// Text to start with, as a quotation.
  final String? quote;

  /// Shown above the text.
  final Widget? header;
  final bool canBeEmpty;

  @override
  State<MarkdownSheet<T>> createState() => _MarkdownSheetState<T>();
}

Future<T?> showMarkdownSheet<T>(
  BuildContext context,
  MarkdownSheet<T> sheet,
) => showModalBottomSheet<T>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => sheet,
);

class _MarkdownSheetState<T> extends State<MarkdownSheet<T>> {
  final _text = TextEditingController();
  late final DraftStore _drafts = getIt(param1: context.account?.id);
  Timer? _autosave;
  bool _isLoading = true;
  bool _isSending = false;
  bool _isPreview = false;
  TextFormat _format = TextFormat.markdown;

  /// What the site had when the text on this device was begun.
  String? _base;

  /// The site's text has changed since then too.
  bool _hasConflict = false;

  /// Why sending failed.
  ApiException? _error;

  /// Why the text to edit could not be fetched. Nothing can be written until
  /// it has been, or it would replace text never seen.
  ApiException? _loadError;

  /// What an edit started from, to tell whether anything changed.
  String _original = '';

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    final draft = await _drafts.find(widget.draftKey);
    if (widget.load case final load?) {
      try {
        final current = await load();
        _original = current.markdown;
        _format = current.format;
      } on ApiException catch (error) {
        if (mounted) {
          setState(() {
            _loadError = error;
            _isLoading = false;
          });
        }
        return;
      }
    }
    if (!mounted) return;
    _text.text = draft?.text ?? _original;
    final base = draft?.base;
    _hasConflict = base != null && base != _original && _text.text != _original;
    _base = _hasConflict ? base : _original;
    _text.selection = TextSelection.collapsed(offset: _text.text.length);
    if (widget.quote case final quote?) _text.insertQuote(quote);
    _text.addListener(_onEdited);
    setState(() => _isLoading = false);
  }

  void _onEdited() {
    _autosave?.cancel();
    _autosave = Timer(const Duration(milliseconds: 600), _saveDraft);
  }

  void _saveDraft() {
    final text = _text.text;
    unawaited(
      _drafts.write(
        widget.draftKey,
        text == _original ? '' : text,
        base: widget.load == null ? null : _base,
      ),
    );
  }

  /// Settles which of two versions to go on with.
  void _resolve({required bool keep}) {
    if (!keep) _text.text = _original;
    setState(() {
      _hasConflict = false;
      _base = _original;
    });
    _saveDraft();
  }

  Future<void> _send() async {
    setState(() {
      _isSending = true;
      _error = null;
    });
    try {
      final sent = await widget.send(_text.text.trim());
      _autosave?.cancel();
      _text.removeListener(_onEdited);
      await _drafts.discard(widget.draftKey);
      if (mounted) Navigator.pop(context, sent);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _isSending = false;
      });
    }
  }

  @override
  void dispose() {
    if (_autosave?.isActive ?? false) {
      _autosave!.cancel();
      _saveDraft();
    }
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final error = _error;
    final loadError = _loadError;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              0,
              AppSpacing.lg,
              AppSpacing.sm,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                ValueListenableBuilder(
                  valueListenable: _text,
                  builder: (context, value, _) => FilledButton(
                    onPressed:
                        _isSending ||
                            _isLoading ||
                            _hasConflict ||
                            _format == TextFormat.richText ||
                            loadError != null ||
                            value.text.trim() == _original.trim() ||
                            (!widget.canBeEmpty && value.text.trim().isEmpty)
                        ? null
                        : _send,
                    child: _isSending
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(widget.action),
                  ),
                ),
              ],
            ),
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              child: Text(
                error.localizedMessage(l10n),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          if (_hasConflict)
            RestoredBanner(
              hasConflict: true,
              onDiscard: () => _resolve(keep: false),
              onKeep: () => _resolve(keep: true),
            )
          else if (_format == TextFormat.simpleRichText)
            const RichTextNotice(),
          Expanded(
            child: _isLoading
                ? const Center(child: BrandedProgressIndicator())
                : loadError != null
                ? AppErrorView(error: loadError, onRetry: _load)
                : _format == TextFormat.richText
                ? SiteOnlyView(
                    page: widget.sitePage!,
                    unsentText: _text.text == _original ? null : _text.text,
                  )
                : _isPreview
                ? SingleChildScrollView(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: MarkdownPreview(_text.text),
                  )
                : ListView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                    ),
                    children: [
                      ?widget.header,
                      TextField(
                        controller: _text,
                        autofocus: true,
                        readOnly: _isSending,
                        maxLines: null,
                        minLines: 6,
                        inputFormatters: const [MarkdownContinuation()],
                        textCapitalization: TextCapitalization.sentences,
                        style: ContentTheme.of(context).compact.body,
                        decoration: InputDecoration(
                          hintText: l10n.composeHint,
                          hintStyle: ContentTheme.of(context).compact.body
                              .copyWith(
                                color: Theme.of(context).colorScheme.outline,
                              ),
                          filled: false,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: AppSpacing.sm,
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
          if (loadError == null && _format != TextFormat.richText) ...[
            const Divider(),
            SafeArea(
              top: false,
              child: Row(
                children: [
                  Expanded(
                    child: _isPreview
                        ? const SizedBox(height: AppSpacing.minTouchTarget)
                        : AbsorbPointer(
                            absorbing: _isSending,
                            child: MarkdownToolbar(controller: _text),
                          ),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _isPreview = !_isPreview),
                    child: Text(_isPreview ? l10n.write : l10n.preview),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
