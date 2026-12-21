// (c) 2020-2021 Dian Iliev (Tuntorius)
// This code is licensed under MIT license (see LICENSE.md for details)

import 'package:flutter/material.dart';
import 'package:mighty_plug_manager/UI/popups/alertDialogs.dart';
import 'package:mighty_plug_manager/bluetooth/NuxDeviceControl.dart';
import 'package:mighty_plug_manager/platform/fileSaver.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:qr_utils/qr_utils.dart';
import '../../platform/platformUtils.dart';
import '../popups/exportQRCode.dart';
import '../popups/unsavedChanges.dart';
import '../utils.dart';
import '../widgets/presets/channelSelector.dart';
import '../../bluetooth/devices/NuxDevice.dart';
import '../widgets/rounded_icon_button.dart';

enum _ToneMenu { saveAsNew, saveToDevice, scanQR, importQR, shareQR }

class PresetEditor extends StatefulWidget {
  const PresetEditor({super.key});
  @override
  _PresetEditorState createState() => _PresetEditorState();
}

class _PresetEditorState extends State<PresetEditor> {
  late NuxDevice device;

  @override
  void initState() {
    super.initState();
    device = NuxDeviceControl.instance().device;
    device.addListener(onDeviceDataChanged);
    NuxDeviceControl.instance().addListener(onDeviceChanged);
  }

  @override
  void dispose() {
    super.dispose();
    device.removeListener(onDeviceDataChanged);
    NuxDeviceControl.instance().removeListener(onDeviceChanged);
  }

  void onDeviceChanged() {
    if (device != NuxDeviceControl.instance().device) {
      device.removeListener(onDeviceDataChanged);
      device = NuxDeviceControl.instance().device;
      device.addListener(onDeviceDataChanged);
    }
    setState(() {});
  }

  void savePresetToDevice() {
    if (device.deviceControl.isConnected) {
      AlertDialogs.showConfirmDialog(context,
          title: "Save to Mighty Plug",
          cancelButton: "Cancel",
          confirmButton: "Save",
          confirmColor: Colors.red,
          description:
              "This replaces the sound on channel ${device.selectedChannel + 1} of the Mighty Plug.",
          onConfirm: (val) {
        if (!val) return;
        device.saveNuxPreset();
        //without a preset in the list this is where the sound is saved
        if (NuxDeviceControl.instance().presetUUID.isEmpty) {
          NuxDeviceControl.instance().markSoundSaved();
        }
      });
    }
  }

  void onDeviceDataChanged() {
    setState(() {});
  }

  Widget wrapContainer(bool isExpanded, List<Widget> children) {
    if (isExpanded) {
      return ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 592),
        child: Column(children: children),
      );
    } else {
      return ListView(children: children);
    }
  }

  void onMenu(_ToneMenu action) async {
    switch (action) {
      case _ToneMenu.saveAsNew:
        await saveSound(context, asNew: true);
        break;
      case _ToneMenu.saveToDevice:
        savePresetToDevice();
        break;
      case _ToneMenu.scanQR:
        if (!await confirmUnsavedChanges(context)) return;
        var result = await Permission.camera.request();
        if (result.isPermanentlyDenied) {
          //TODO: Explain why camera is needed and open settings
        }
        final content = await QrUtils.scanQR;
        if (content?.isNotEmpty ?? false) {
          setupFromQRData(content!);
          setState(() {});
        }
        break;
      case _ToneMenu.importQR:
        if (!await confirmUnsavedChanges(context)) return;
        if (PlatformUtils.isAndroid) {
          openFile("image/*").then((value) async {
            final content = await QrUtils.scanImageFromData(value);
            if (content != null) {
              setupFromQRData(content);
              setState(() {});
            } else {
              showQRError();
            }
          });
        } else if (PlatformUtils.isIOS) {
          final content = await QrUtils.scanImage();
          if (content != null) {
            setupFromQRData(content);
            setState(() {});
          } else {
            showQRError();
          }
        }
        break;
      case _ToneMenu.shareQR:
        var qr = device.channelToQR(device.selectedChannel);
        var name = device.deviceControl.presetName;
        Image img = await QrUtils.generateQR(qr);
        if (name.isEmpty) {
          AlertDialogs.showInputDialog(context,
              title: "Enter preset name",
              description: "It will be displayed below the QR code.",
              value: "",
              onConfirm: (value) => {showQRExport(img, value)});
        } else
          showQRExport(img, name);
    }
  }

  void showQRExport(Image img, String name) {
    var qrExport = QRExportDialog(img, name, device);
    showDialog(
      context: context,
      builder: (BuildContext context) => qrExport.buildDialog(context),
    );
  }

  void showQRError() {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        backgroundColor: Colors.red,
        content: Text(
          "Error decoding QR code!",
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white, fontSize: 20),
        )));
  }

  void setupFromQRData(String qrData) {
    var result = device.setupFromQRData(qrData);
    bool success = result == PresetQRError.Ok;
    NuxDeviceControl.instance().changes.clearHistory();
    if (success) NuxDeviceControl.instance().markSoundUnsaved();
    setState(() {});

    var message = QrUtils.QRMessages[result.index];
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        backgroundColor: success ? Colors.green : Colors.red,
        content: Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white, fontSize: 20),
        )));
  }

  @override
  Widget build(BuildContext context) {
    var layout = getEditorLayoutMode(MediaQuery.of(context));

    bool uploadPresetEnabled =
        device.deviceControl.isConnected && device.presetSaveSupport;

    final control = NuxDeviceControl.instance();

    return SafeArea(
      child: wrapContainer(
        layout == EditorLayoutMode.expand,
        [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8.0),
            child: ButtonTheme(
              minWidth: 55,
              height: 45,
              buttonColor: Colors.blue,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      RoundedIconButton(
                        onPressed: NuxDeviceControl.instance().changes.canUndo
                            ? () {
                                var changes =
                                    NuxDeviceControl.instance().changes;
                                if (changes.canUndo) changes.undo();
                                setState(() {});
                              }
                            : null,
                        tooltip: "Undo",
                        icon: const Icon(Icons.undo),
                      ),
                      const SizedBox(
                        width: 2,
                      ),
                      RoundedIconButton(
                        onPressed: NuxDeviceControl.instance().changes.canRedo
                            ? () {
                                var changes =
                                    NuxDeviceControl.instance().changes;
                                if (changes.canRedo) changes.redo();
                                setState(() {});
                              }
                            : null,
                        icon: const Icon(Icons.redo),
                        tooltip: "Redo",
                        //padding: EdgeInsets.zero,
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      ToggleButtons(
                        constraints: const BoxConstraints(
                            minWidth: 55,
                            maxWidth: 55,
                            minHeight: 45,
                            maxHeight: 45),
                        isSelected: [
                          !NuxDeviceControl.instance().changes.canUndo
                        ],
                        selectedBorderColor: Colors.transparent,
                        borderColor: Colors.blue,
                        borderRadius: BorderRadius.circular(3),
                        color: Colors.white,
                        fillColor: Colors.blue,
                        disabledColor: Colors.grey,
                        onPressed:
                            NuxDeviceControl.instance().changes.canUndo ||
                                    NuxDeviceControl.instance().changes.canRedo
                                ? (val) {
                                    var changes =
                                        NuxDeviceControl.instance().changes;
                                    if (changes.canUndo) {
                                      //we can go back (that's bad though)
                                      while (changes.canUndo) {
                                        changes.undo();
                                      }
                                    } else {
                                      while (changes.canRedo) {
                                        changes.redo();
                                      }
                                    }
                                    setState(() {});
                                  }
                                : null,
                        children: const [
                          Tooltip(
                              message: "Switch before/after",
                              child: Icon(Icons.compare))
                        ],
                      )
                    ],
                  ),
                  Row(
                    children: [
                      ElevatedButton(
                        onPressed: control.hasUnsavedChanges ||
                                control.presetUUID.isEmpty
                            ? () => saveSound(context)
                            : null,
                        child: const Text("Save"),
                      ),
                      PopupMenuButton<_ToneMenu>(
                        icon: const Icon(Icons.more_vert),
                        onSelected: onMenu,
                        itemBuilder: (context) => [
                          const PopupMenuItem(
                              value: _ToneMenu.saveAsNew,
                              child: Text("Save as new")),
                          PopupMenuItem(
                              value: _ToneMenu.saveToDevice,
                              enabled: uploadPresetEnabled,
                              child: const Text("Save to Mighty Plug")),
                          const PopupMenuDivider(),
                          const PopupMenuItem(
                              value: _ToneMenu.scanQR,
                              child: Text("Scan QR code")),
                          const PopupMenuItem(
                              value: _ToneMenu.importQR,
                              child: Text("QR code from a picture")),
                          const PopupMenuItem(
                              value: _ToneMenu.shareQR,
                              child: Text("Share as QR code")),
                        ],
                      ),
                    ],
                  )
                ],
              ),
            ),
          ),
          if (layout == EditorLayoutMode.expand)
            Flexible(child: ChannelSelector(device: device))
          else
            ChannelSelector(device: device)
        ],
      ),
    );
  }
}
