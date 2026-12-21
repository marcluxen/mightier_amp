import 'package:flutter/material.dart';

import '../setlist_player/setlistPlayerState.dart';
import 'setlistPlayer.dart';

class JamtracksView extends StatelessWidget {
  final Widget child;
  const JamtracksView({Key? key, required this.child}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final expanded = SetlistPlayerState.instance().expanded;
    return Column(
      children: [
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              child,
              if (expanded) const SetlistPlayer(),
            ],
          ),
        ),
        if (!expanded) const SetlistMiniPlayer(),
      ],
    );
  }
}
