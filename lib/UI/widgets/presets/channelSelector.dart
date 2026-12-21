// (c) 2020-2021 Dian Iliev (Tuntorius)
// This code is licensed under MIT license (see LICENSE.md for details)
//

import 'package:flutter/material.dart';
import '../../../bluetooth/devices/presets/Preset.dart';
import '../../../bluetooth/devices/NuxDevice.dart';
import '../../../audio/setlist_player/setlistPlayerState.dart';
import '../../popups/unsavedChanges.dart';
import '../../theme.dart';
import '../../utils.dart';
import 'effectSelector.dart';

class ChannelSelector extends StatefulWidget {
  final NuxDevice device;
  const ChannelSelector({Key? key, required this.device}) : super(key: key);

  @override
  State createState() => _ChannelSelectorState();
}

class _ChannelSelectorState extends State<ChannelSelector> {
  late List<Preset> _presets;
  EditorLayoutMode layout = EditorLayoutMode.expand;

  @override
  void initState() {
    super.initState();
  }

  List<Widget> _createButtons(double _width) {
    var disabledColor = Theme.of(context).disabledColor;
    List<Widget> buttons = <Widget>[];

    var tooltip = "";
    _presets = widget.device.getPresetsList();
    int row1 = _width < 330 && _presets.length > 4
        ? (_presets.length / 2).ceil()
        : _presets.length;

    double width = (_width / row1).floorToDouble();
    for (int i = 0; i < _presets.length; i++) {
      var col = i == widget.device.selectedChannel
          ? _presets[widget.device.selectedChannel].channelColor
          : disabledColor;

      Widget buttonBody;
      if (widget.device.longChannelNames) {
        tooltip = _presets[i].channelName;
        buttonBody = Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              widget.device.getChannelActive(i)
                  ? Icons.circle
                  : Icons.circle_outlined,
              color: col,
              size: 32,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6.0),
              child: FittedBox(
                  fit: BoxFit.fill, child: Text(_presets[i].channelName)),
            ),
          ],
        );
      } else {
        tooltip = "Channel ${i + 1}";
        buttonBody = Stack(
          alignment: Alignment.center,
          children: [
            Icon(
              widget.device.getChannelActive(i)
                  ? Icons.circle
                  : Icons.circle_outlined,
              color: col,
              size: 32,
            ),
            Text(
              _presets[i].channelName,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        );
      }

      var button = GestureDetector(
        onTap: () async {
          if (widget.device.selectedChannel == i) return;
          if (!await confirmUnsavedChanges(context)) return;
          SetlistPlayerState.instance().userChangedSound();
          widget.device.setSelectedChannel(i,
              notifyBT: true, sendFullPreset: false, notifyUI: true);
          widget.device
              .getPreset(widget.device.selectedChannel)
              .setupPresetFromNuxData();
          widget.device.deviceControl.changes.clearHistory();
          widget.device.deviceControl.forceNotifyListeners();
        },
        onLongPress: () {
          widget.device.toggleChannelActive(i);
        },
        child: Container(
          //use container with color to expand hittest area for the gesture detector
          //better to use the same as the background color to imitate transparency
          //than to use translucent hittest (slow)
          color: Theme.of(context).scaffoldBackgroundColor,
          width: width,
          height:
              AppThemeConfig.toggleButtonHeight(widget.device.longChannelNames),
          child: Semantics(
            selected: widget.device.selectedChannel == i,
            label: tooltip,
            child: ExcludeSemantics(child: buttonBody),
          ),
        ),
      );
      buttons.add(button);
    }

    return buttons;
  }

  @override
  Widget build(BuildContext context) {
    layout = getEditorLayoutMode(MediaQuery.of(context));

    _presets = widget.device.getPresetsList();

    return Column(
      mainAxisSize: MainAxisSize.max,
      mainAxisAlignment: MainAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: Container(
            decoration: BoxDecoration(
                color: Colors.grey[800],
                border: Border.all(color: Theme.of(context).disabledColor),
                borderRadius: BorderRadius.circular(6)),
            child: Row(
              mainAxisSize: MainAxisSize.max,
              children: [
                Expanded(
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 60),
                    color: Colors.grey[900],
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        return Wrap(
                          alignment: WrapAlignment.center,
                          runAlignment: WrapAlignment.center,
                          children: _createButtons(constraints.maxWidth),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (layout == EditorLayoutMode.expand)
          Expanded(
            child: EffectSelector(
                device: widget.device,
                preset: _presets[widget.device.selectedChannel]),
          )
        else
          EffectSelector(
              device: widget.device,
              preset: _presets[widget.device.selectedChannel])
      ],
    );
  }
}
