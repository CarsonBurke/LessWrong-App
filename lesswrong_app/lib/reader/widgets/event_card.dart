import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' as intl;
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/auth/require_account.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/navigation/link_preview_sheet.dart';
import 'package:lesswrong_app/navigation/open_link.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/resource/resource.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// When, where and who for an event, and a way to say one is coming.
class EventCard extends StatefulWidget {
  const EventCard(this.post, this.event, {super.key});

  final Post post;
  final EventInfo event;

  @override
  State<EventCard> createState() => _EventCardState();
}

class _EventCardState extends State<EventCard> {
  bool _isSending = false;

  Future<void> _rsvp(String response, {required bool isWithdrawn}) async {
    final user = context.requireAccount();
    if (user == null) return;
    setState(() => _isSending = true);
    final posts = getIt<PostsRepository>();
    final name = user.displayName;
    try {
      if (isWithdrawn) {
        await posts.cancelRsvp(widget.post.id, name: name, userId: user.id);
      } else {
        await posts.rsvp(widget.post.id, name: name, response: response);
      }
      if (mounted) await context.read<ResourceCubit<PostDetail>>().load();
    } on ApiException catch (error) {
      if (mounted) context.showFailure(error);
    }
    if (mounted) setState(() => _isSending = false);
  }

  void _openMap() {
    final event = widget.event;
    final (latitude, longitude) = (event.latitude, event.longitude);
    final position = latitude == null || longitude == null
        ? '0,0'
        : '$latitude,$longitude';
    unawaited(
      openInBrowser(
        context,
        Uri(
          scheme: 'geo',
          path: position,
          queryParameters: {'q': event.location},
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final event = widget.event;
    final locale = l10n.localeName;
    final start = event.startTime?.toLocal();
    final end = event.endTime?.toLocal();
    final groupId = event.groupId;
    final userId = context.watchAccountId();
    final mine = event.rsvps
        .where((rsvp) => userId != null && rsvp.userId == userId)
        .firstOrNull;
    final going = event.rsvps.where((rsvp) => rsvp.response != 'no');

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (start != null)
              ListTile(
                leading: const Icon(Icons.event_rounded),
                title: Text(intl.DateFormat.yMMMMEEEEd(locale).format(start)),
                subtitle: Text(
                  [
                    intl.DateFormat.jm(locale).format(start),
                    if (end != null && DateUtils.isSameDay(start, end))
                      intl.DateFormat.jm(locale).format(end)
                    else if (end != null)
                      intl.DateFormat.MMMd(locale).add_jm().format(end),
                  ].join(' – '),
                ),
              ),
            if (event.isOnline)
              ListTile(
                leading: const Icon(Icons.videocam_outlined),
                title: Text(l10n.online),
              )
            else if (event.location.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.place_outlined),
                title: Text(event.location),
                trailing: const Icon(Icons.map_outlined, size: 20),
                onTap: _openMap,
              ),
            if (groupId != null)
              ListTile(
                leading: const Icon(Icons.groups_outlined),
                title: Text(event.groupName),
                onTap: () => context.push('/groups/$groupId'),
              ),
            if (event.contactInfo.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.alternate_email_rounded),
                title: SelectableText(event.contactInfo),
              ),
            for (final MapEntry(key: label, value: url) in event.links.entries)
              ListTile(
                leading: const Icon(Icons.link_rounded),
                title: Text(label),
                subtitle: switch (Uri.tryParse(url)?.host) {
                  null || '' => null,
                  final host => Text(host.replaceFirst('www.', '')),
                },
                onTap: () => openLink(context, url),
                onLongPress: () => showLinkPreview(context, url),
              ),
            if (event.hasRsvps) ...[
              if (going.isNotEmpty)
                ListTile(
                  leading: const Icon(Icons.how_to_reg_outlined),
                  title: Text(l10n.eventGoing(going.length)),
                  subtitle: Text(going.map((rsvp) => rsvp.name).join(', ')),
                ),
              Padding(
                padding: const EdgeInsets.all(AppSpacing.sm),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: AppSpacing.sm,
                  children: [
                    for (final (response, label) in [
                      ('yes', l10n.rsvpYes),
                      ('maybe', l10n.rsvpMaybe),
                      ('no', l10n.rsvpNo),
                    ])
                      ChoiceChip(
                        label: Text(label),
                        selected: mine?.response == response,
                        onSelected: _isSending
                            ? null
                            : (_) => _rsvp(
                                response,
                                isWithdrawn: mine?.response == response,
                              ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
