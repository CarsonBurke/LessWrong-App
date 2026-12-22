import 'package:lesswrong_app/api/api_config.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/navigation/open_link.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// Stands in for an address the app has no page for.
class NotFoundPage extends StatelessWidget {
  const NotFoundPage(this.uri, {super.key});

  final Uri uri;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: AppEmptyView(
      icon: Icons.explore_off_outlined,
      title: context.l10n.errorNotFoundTitle,
      action: OutlinedButton(
        onPressed: () =>
            openInBrowser(context, ApiConfig.webUrl(uri.toString())),
        child: Text(context.l10n.openInBrowser),
      ),
    ),
  );
}
