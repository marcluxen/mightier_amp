import 'package:flutter/material.dart';

import '../../bluetooth/NuxDeviceControl.dart';
import '../../platform/presetsStorage.dart';
import 'savePreset.dart';

///Saves over the loaded preset. Asks for a name when no preset is loaded
///or [asNew] is set. Returns true if the sound was saved.
Future<bool> saveSound(BuildContext context, {bool asNew = false}) async {
  final control = NuxDeviceControl.instance();
  final stored = control.presetUUID.isEmpty
      ? null
      : PresetsStorage().findPresetByUuid(control.presetUUID);

  if (stored != null && !asNew) {
    final category = PresetsStorage().findCategoryOfPreset(stored)!;
    PresetsStorage().savePreset(
        control.device.presetToJson(), stored["name"], category["name"]);
    control.markSoundSaved();
    return true;
  }

  final dialog = SavePresetDialog(
      device: control.device, confirmColor: Theme.of(context).hintColor);
  final saved = await showDialog<bool>(
    context: context,
    builder: (context) => dialog.buildDialog(control.device, context),
  );
  return saved ?? false;
}

///Call before anything that replaces the current sound.
///Returns false if the user wants to stay with it.
Future<bool> confirmUnsavedChanges(BuildContext context) async {
  final control = NuxDeviceControl.instance();
  if (!control.hasUnsavedChanges) return true;

  final name = control.presetName.isEmpty ? "this sound" : control.presetName;
  final save = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text("Unsaved changes"),
      content: Text("You changed $name. Save it first?"),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text("Cancel")),
        TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text("Don't save")),
        TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text("Save",
                style: TextStyle(color: Theme.of(context).hintColor))),
      ],
    ),
  );
  if (save == null) return false;
  if (!save) return true;
  if (!context.mounted) return false;
  return saveSound(context);
}
