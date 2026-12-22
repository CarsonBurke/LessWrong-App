import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/auth/require_account.dart';
import 'package:lesswrong_app/auth/widgets/sign_in_prompt.dart';
import 'package:lesswrong_app/compose/markdown_field.dart';
import 'package:lesswrong_app/compose/widgets/edit_notices.dart';
import 'package:lesswrong_app/compose/widgets/publish_sheet.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/storage/storage.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// Writes a post.
///
/// Every change is kept on the device as it is typed, so leaving, losing the
/// connection or running out of battery costs nothing. The site hears of it
/// when the draft is saved or the post published.
class PostEditorPage extends StatelessWidget {
  const PostEditorPage({this.postId, super.key});

  /// The post to edit, or `null` for a new one.
  final String? postId;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final userId = context.watchAccountId();
    if (userId == null) {
      return Scaffold(
        appBar: AppBar(),
        body: SignInPrompt(
          icon: Icons.edit_rounded,
          title: l10n.writeSignedOutTitle,
          message: l10n.writeSignedOutMessage,
        ),
      );
    }
    return _PostEditor(postId: postId, userId: userId);
  }
}

class _PostEditor extends StatefulWidget {
  const _PostEditor({required this.postId, required this.userId});

  final String? postId;
  final String userId;

  @override
  State<_PostEditor> createState() => _PostEditorState();
}

class _PostEditorState extends State<_PostEditor> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  final _bodyFocus = FocusNode();
  late final DraftStore _drafts = getIt(param1: widget.userId);
  Timer? _autosave;

  /// Changes once a new post has been saved to the site.
  late String? _postId = widget.postId;

  /// The version on the site, or `null` if it could not be loaded.
  late PostDraft? _saved = widget.postId == null ? const PostDraft() : null;

  /// Everything but the text, which lives in the controllers. Whether it is a
  /// draft is as the site has it, whatever the writer is about to do.
  PostDraft _options = const PostDraft();

  /// What the site had when the changes on this device were begun.
  PostDraft? _base;

  /// The same thing was changed on the site and on this device since.
  bool _hasConflict = false;
  bool _isLoading = true;
  bool _isSaving = false;
  bool _isPreview = false;

  /// Unsaved changes from an earlier visit were brought back.
  bool _wasRestored = false;
  ApiException? _error;

  PostDraft get _current =>
      _options.copyWith(title: _title.text, markdown: _body.text);

  /// Without the site's version there is no telling what saving would
  /// replace, or whether it would publish.
  bool get _canSave => !_isSaving && !_hasConflict && _saved != null;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    _title.addListener(_onEdited);
    _body.addListener(_onEdited);
  }

  @override
  void dispose() {
    if (_autosave?.isActive ?? false) {
      _autosave!.cancel();
      unawaited(_keep());
    }
    _title.dispose();
    _body.dispose();
    _bodyFocus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    final kept = await _drafts.find(DraftKey.post(_postId));
    final local = _decode(kept?.text);
    final base = _decode(kept?.base);
    if (_postId case final id?) {
      try {
        _saved = await getIt<PostsRepository>().fetchForEditing(
          id,
          userId: widget.userId,
        );
      } on ApiException catch (error) {
        // What was kept is worth more than an error page.
        if (local == null) {
          if (!mounted) return;
          setState(() {
            _error = error;
            _isLoading = false;
          });
          return;
        }
      }
    }
    if (!mounted) return;
    final saved = _saved;
    final draft = saved == null
        ? local!
        : local?.onTopOf(saved, base: base) ?? saved;
    _show(draft);
    setState(() {
      _wasRestored = draft != saved;
      _hasConflict =
          local != null &&
          saved != null &&
          base != null &&
          local.conflictsWith(saved, base: base);
      _base = saved == null || _hasConflict ? base : saved;
      _isLoading = false;
    });
  }

  static String _encode(PostDraft draft) => jsonEncode(draft.toLocalJson());

  static PostDraft? _decode(String? json) => json == null
      ? null
      : PostDraft.fromLocalJson(
          (jsonDecode(json) as Map).cast<String, dynamic>(),
        );

  void _show(PostDraft draft) {
    _options = draft;
    _title.text = draft.title;
    _body.text = draft.markdown;
    _autosave?.cancel();
  }

  void _onEdited() {
    if (_isLoading) return;
    _autosave?.cancel();
    _autosave = Timer(const Duration(milliseconds: 600), _keep);
  }

  Future<void> _keep() {
    final draft = _current;
    final base = _postId == null ? null : _base;
    return _drafts.write(
      DraftKey.post(_postId),
      draft == _saved || draft.isBlank ? '' : _encode(draft),
      base: base == null ? null : _encode(base),
    );
  }

  /// Asks the site again for the version that could not be loaded.
  Future<void> _reconnect() async {
    _autosave?.cancel();
    await _keep();
    if (mounted) await _load();
  }

  void _keepChanges() {
    setState(() {
      _wasRestored = false;
      _hasConflict = false;
      _base = _saved;
    });
    unawaited(_keep());
  }

  void _change(PostDraft Function(PostDraft draft) change) {
    setState(() => _options = change(_current));
    _onEdited();
  }

  Future<void> _discardChanges() async {
    final saved = _saved;
    unawaited(_drafts.discard(DraftKey.post(_postId)));
    // Opened without a connection. Without the changes, there is nothing.
    if (saved == null) return _load();
    _show(saved);
    setState(() {
      _wasRestored = false;
      _hasConflict = false;
      _base = saved;
    });
  }

  /// Sends the post to the site, as a draft or for all to read. Returns where
  /// it can be read, or `null` if that failed.
  Future<String?> _save({required bool isDraft}) async {
    final saved = _saved;
    if (!_canSave || saved == null) return null;
    if (_title.text.trim().isEmpty) {
      context.showMessage(context.l10n.postNeedsTitle);
      return null;
    }
    FocusScope.of(context).unfocus();
    final typed = _current;
    setState(() => _isSaving = true);
    final posts = getIt<PostsRepository>();
    try {
      final Post post;
      if (_postId case final id?) {
        post = await posts.update(
          id,
          typed.copyWith(isDraft: isDraft),
          from: saved,
        );
        await _onSaved(post, typed.copyWith(isDraft: isDraft));
      } else {
        // First as a draft, like the site does. Should publishing fail, trying
        // again publishes that draft and not a second post.
        final draft = typed.copyWith(isDraft: true);
        final created = await posts.create(draft);
        await _onSaved(created, draft);
        if (isDraft) {
          post = created;
        } else {
          final published = typed.copyWith(isDraft: false);
          post = await posts.update(created.id, published, from: draft);
          await _onSaved(post, published);
        }
      }
      if (!mounted) return null;
      setState(() => _isSaving = false);
      return post.location;
    } on ApiException catch (error) {
      if (!mounted) return null;
      setState(() => _isSaving = false);
      context.showFailure(error);
      return null;
    }
  }

  /// Notes that the site now has [draft]. Nothing can have been typed since,
  /// and the page may have been closed.
  Future<void> _onSaved(Post post, PostDraft draft) async {
    _autosave?.cancel();
    final key = DraftKey.post(_postId);
    _postId = post.id;
    _options = _saved = _base = draft.copyWith(hasPendingText: false);
    _wasRestored = false;
    await _drafts.discard(key);
  }

  Future<void> _saveDraft() async {
    final location = await _save(isDraft: true);
    if (location != null && mounted) {
      context.showMessage(context.l10n.draftSaved);
    }
  }

  Future<void> _publish() async {
    if (_title.text.trim().isEmpty) {
      return context.showMessage(context.l10n.postNeedsTitle);
    }
    FocusScope.of(context).unfocus();
    final chosen = await showPublishSheet(context, _current);
    if (chosen == null || !mounted) return;
    _change((_) => chosen);
    final location = await _save(isDraft: false);
    if (location != null && mounted) context.pushReplacement(location);
  }

  Future<void> _editLink() async {
    final link = await showDialog<String>(
      context: context,
      builder: (_) => _LinkDialog(initialUrl: _options.linkUrl ?? ''),
    );
    if (link != null) _change((draft) => draft.copyWith(linkUrl: link));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final content = ContentTheme.of(context);
    final isPublished = _postId != null && !_options.isDraft;
    final error = _error;

    if (_saved?.isRichText ?? false) {
      return Scaffold(
        appBar: AppBar(),
        body: SiteOnlyView(
          page: ApiConfig.webUrl('/editPost?postId=$_postId'),
          unsentText: _wasRestored ? _body.text : null,
        ),
      );
    }
    if (_isLoading || error != null) {
      return Scaffold(
        appBar: AppBar(),
        body: error == null
            ? const Center(child: BrandedProgressIndicator())
            : AppErrorView(error: error, onRetry: _load),
      );
    }
    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: _isPreview ? l10n.write : l10n.preview,
            icon: Icon(
              _isPreview ? Icons.edit_outlined : Icons.visibility_outlined,
            ),
            onPressed: () {
              FocusScope.of(context).unfocus();
              setState(() => _isPreview = !_isPreview);
            },
          ),
          PopupMenuButton<VoidCallback>(
            enabled: _canSave,
            onSelected: (action) => action(),
            itemBuilder: (_) => [
              if (!isPublished)
                PopupMenuItem(value: _saveDraft, child: Text(l10n.draftSave)),
              PopupMenuItem(value: _editLink, child: Text(l10n.linkPost)),
            ],
          ),
          const SizedBox(width: AppSpacing.xs),
          FilledButton(
            onPressed: _canSave ? _publish : null,
            child: _isSaving
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(isPublished ? l10n.save : l10n.publish),
          ),
          const SizedBox(width: AppSpacing.md),
        ],
      ),
      body: SafeArea(
        child: AbsorbPointer(
          absorbing: _isSaving,
          child: Column(
            children: [
              if (_saved == null)
                MaterialBanner(
                  content: Text(l10n.draftSiteUnreachable),
                  actions: [
                    TextButton(onPressed: _reconnect, child: Text(l10n.retry)),
                  ],
                )
              else if (_wasRestored)
                RestoredBanner(
                  hasConflict: _hasConflict,
                  onDiscard: _discardChanges,
                  onKeep: _keepChanges,
                ),
              Expanded(
                child: ReadableWidth(
                  child: _isPreview
                      ? ListView(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          children: [
                            Text(
                              _title.text,
                              style: theme.textTheme.headlineMedium,
                            ),
                            const SizedBox(height: AppSpacing.xl),
                            MarkdownPreview(_body.text, theme: content),
                          ],
                        )
                      : ListView(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          children: [
                            TextField(
                              controller: _title,
                              autofocus: _postId == null && _title.text.isEmpty,
                              maxLines: null,
                              inputFormatters: [
                                _SingleLine(onEnter: _bodyFocus.requestFocus),
                              ],
                              textCapitalization: TextCapitalization.sentences,
                              textInputAction: TextInputAction.next,
                              onSubmitted: (_) => _bodyFocus.requestFocus(),
                              style: theme.textTheme.headlineMedium,
                              decoration: InputDecoration(
                                hintText: l10n.postTitleHint,
                                hintStyle: theme.textTheme.headlineMedium
                                    ?.copyWith(
                                      color: theme.colorScheme.outline,
                                    ),
                                filled: false,
                                contentPadding: EdgeInsets.zero,
                              ),
                            ),
                            if (_options.linkUrl case final url?
                                when url.isNotEmpty)
                              Align(
                                alignment: Alignment.centerLeft,
                                child: InputChip(
                                  avatar: const Icon(Icons.link_rounded),
                                  label: Text(url),
                                  onPressed: _editLink,
                                  onDeleted: () => _change(
                                    (draft) => draft.copyWith(linkUrl: ''),
                                  ),
                                ),
                              ),
                            const SizedBox(height: AppSpacing.lg),
                            TextField(
                              controller: _body,
                              focusNode: _bodyFocus,
                              maxLines: null,
                              minLines: 12,
                              inputFormatters: const [MarkdownContinuation()],
                              textCapitalization: TextCapitalization.sentences,
                              style: content.body,
                              decoration: InputDecoration(
                                hintText: l10n.composeHint,
                                hintStyle: content.body.copyWith(
                                  color: theme.colorScheme.outline,
                                ),
                                filled: false,
                                contentPadding: EdgeInsets.zero,
                              ),
                            ),
                          ],
                        ),
                ),
              ),
              if (!_isPreview) ...[
                const Divider(),
                Row(
                  children: [
                    Expanded(child: MarkdownToolbar(controller: _body)),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                      ),
                      child: ValueListenableBuilder(
                        valueListenable: _body,
                        builder: (_, value, _) => Text(
                          l10n.wordCount(_countWords(value.text)),
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static final _word = RegExp(r'\S+');

  static int _countWords(String text) => _word.allMatches(text).length;
}

class _LinkDialog extends StatefulWidget {
  const _LinkDialog({required this.initialUrl});

  final String initialUrl;

  @override
  State<_LinkDialog> createState() => _LinkDialogState();
}

class _LinkDialogState extends State<_LinkDialog> {
  late final _url = TextEditingController(text: widget.initialUrl);

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    void submit() => Navigator.pop(context, _url.text.trim());
    return AlertDialog(
      title: Text(l10n.linkPost),
      content: TextField(
        controller: _url,
        autofocus: true,
        keyboardType: TextInputType.url,
        autocorrect: false,
        decoration: const InputDecoration(hintText: 'https://'),
        onSubmitted: (_) => submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(onPressed: submit, child: Text(l10n.save)),
      ],
    );
  }
}

/// Lets a title wrap without letting it have line breaks. The Enter key of a
/// real keyboard moves on instead.
class _SingleLine extends TextInputFormatter {
  _SingleLine({required this.onEnter});

  final VoidCallback onEnter;
  static final RegExp _breaks = RegExp(r'\s*\n\s*');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (!newValue.text.contains('\n')) return newValue;
    if (newValue.text.length == oldValue.text.length + 1) {
      onEnter();
      return oldValue;
    }
    // Pasted.
    final text = newValue.text.replaceAll(_breaks, ' ');
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
