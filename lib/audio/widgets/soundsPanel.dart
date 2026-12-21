import 'package:flutter/material.dart';

///Chooses a preset and sets it at the current spot of the song
class SoundsPanel extends StatelessWidget {
  final String soundName;
  final VoidCallback onChooseSound;
  final VoidCallback? onSetHere;
  final String position;

  const SoundsPanel(
      {super.key,
      required this.soundName,
      required this.onChooseSound,
      required this.onSetHere,
      required this.position});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      children: [
        Card(
          margin: EdgeInsets.zero,
          color: Colors.grey[800],
          child: ListTile(
            title: Text(soundName.isEmpty ? "Choose a preset" : soundName),
            subtitle: soundName.isEmpty ? null : const Text("Tap to change"),
            trailing: const Icon(Icons.keyboard_arrow_right),
            onTap: onChooseSound,
          ),
        ),
        const SizedBox(height: 12),
        ElevatedButton(
          onPressed: onSetHere,
          style: ElevatedButton.styleFrom(minimumSize: const Size(0, 48)),
          child: Text("Set here ($position)"),
        ),
      ],
    );
  }
}
