import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/api/api_config.dart';
import 'package:lesswrong_app/auth/require_account.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/navigation/site_links.dart';
import 'package:lesswrong_app/widgets/messages.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// Follows a link found in content: pages the app knows open in the app, and
/// everything else in a browser tab.
Future<void> openLink(BuildContext context, String href) async {
  final uri = Uri.tryParse(href.trim());
  if (uri == null) return context.showMessage(context.l10n.postOpenFailed);
  final absolute = ApiConfig.baseUri.resolveUri(uri);
  final location = SiteLinks.resolve(absolute);
  if (location != null) {
    await openLocation(context, location);
    return;
  }
  // Pages of the site the app has no equivalent for mostly need an account.
  if (SiteLinks.isSite(absolute) && context.account != null) {
    await openSitePage(context, absolute);
  } else {
    await openInBrowser(context, absolute);
  }
}

/// Opens a page of the site inside the app, already signed in.
Future<void> openSitePage(BuildContext context, Uri uri) => context.push(
  Uri(path: '/web', queryParameters: {'url': '$uri'}).toString(),
);

/// Where the main tabs live.
const tabLocations = ['/home', '/discuss', '/explore', '/inbox', '/you'];

/// Goes to an in-app [location]: tabs are switched to, and everything else
/// opens on top.
Future<void> openLocation(BuildContext context, String location) async {
  if (tabLocations.contains(location)) {
    context.go(location);
  } else {
    await context.push(location);
  }
}

/// What a link may open. Any other scheme would let whoever wrote the link
/// start another app, with whatever they like in the address.
const _schemes = {'https', 'http', 'mailto', 'geo'};

/// Opens [uri] outside the app's own pages.
Future<void> openInBrowser(BuildContext context, Uri uri) async {
  if (!_schemes.contains(uri.scheme)) {
    return context.showMessage(context.l10n.postOpenFailed);
  }
  // A browser tab on top of the app keeps the reader's place. It is also the
  // only choice for lesswrong.com, whose links would otherwise come straight
  // back here. Other apps get first refusal on addresses like YouTube's.
  final isWeb = uri.scheme == 'http' || uri.scheme == 'https';
  final isSite = ApiConfig.siteHosts.contains(uri.host);
  var isOpen = false;
  try {
    if (isWeb && !isSite) {
      isOpen = await launchUrl(
        uri,
        mode: LaunchMode.externalNonBrowserApplication,
      );
    }
    if (!isOpen) {
      isOpen = await launchUrl(
        uri,
        mode: isWeb
            ? LaunchMode.inAppBrowserView
            : LaunchMode.externalApplication,
      );
    }
  } on PlatformException {
    isOpen = false;
  }
  if (!isOpen && context.mounted) {
    context.showMessage(context.l10n.postOpenFailed);
  }
}

/// Shares the web address of an in-app [location].
Future<void> shareLocation(String location, {String? title}) => SharePlus
    .instance
    .share(ShareParams(uri: ApiConfig.webUrl(location), subject: title))
    .then((_) {});

Future<void> copyLink(BuildContext context, String location) async {
  await Clipboard.setData(
    ClipboardData(text: ApiConfig.webUrl(location).toString()),
  );
  if (context.mounted) context.showMessage(context.l10n.linkCopied);
}
