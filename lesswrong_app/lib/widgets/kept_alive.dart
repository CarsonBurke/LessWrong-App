import 'package:flutter/widgets.dart';

/// Keeps a tab as it was left while another one is showing.
class KeptAlive extends StatefulWidget {
  const KeptAlive({required this.child, super.key});

  final Widget child;

  @override
  State<KeptAlive> createState() => _KeptAliveState();
}

class _KeptAliveState extends State<KeptAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
