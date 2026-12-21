// (c) 2020-2021 Dian Iliev (Tuntorius)
// This code is licensed under MIT license (see LICENSE.md for details)

import 'package:flutter/material.dart';
import 'app_drawer.dart';

class BottomBar extends StatefulWidget {
  final void Function(int) onTap;
  final int index;

  const BottomBar({
    Key? key,
    required this.index,
    required this.onTap,
  }) : super(key: key);

  @override
  State<BottomBar> createState() => _BottomBarState();
}

class _BottomBarState extends State<BottomBar> {
  @override
  Widget build(BuildContext context) {
    return BottomNavigationBar(
      currentIndex: widget.index,
      onTap: widget.onTap,
      items: [
        for (final tab in appTabs)
          BottomNavigationBarItem(icon: Icon(tab.icon), label: tab.title),
      ],
    );
  }
}
