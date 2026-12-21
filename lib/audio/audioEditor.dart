// (c) 2020-2021 Dian Iliev (Tuntorius)
// This code is licensed under MIT license (see LICENSE.md for details)

import 'dart:io';
import 'dart:math';

import 'package:audio_waveform/audio_waveform.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:mighty_plug_manager/UI/theme.dart';
import 'package:mighty_plug_manager/UI/widgets/common/nestedWillPopScope.dart';
import 'package:mighty_plug_manager/audio/automationController.dart';
import 'package:mighty_plug_manager/audio/online_sources/sourceResolver.dart';
import 'package:mighty_plug_manager/bluetooth/NuxDeviceControl.dart';
import 'package:mighty_plug_manager/bluetooth/devices/NuxDevice.dart';
import 'package:mighty_plug_manager/platform/simpleSharedPrefs.dart';

import '../UI/popups/selectPreset.dart';
import '../UI/popups/unsavedChanges.dart';
import 'models/jamTrack.dart';
import 'models/trackAutomation.dart';
import 'models/waveform_data.dart';
import 'widgets/eventEditor.dart';
import 'widgets/loopPanel.dart';
import 'widgets/painted_waveform.dart';
import 'setlist_player/setlistPlayerState.dart' show SetlistPlayerState;
import 'trackdata/trackData.dart';
import 'widgets/soundsPanel.dart';
import 'widgets/speedPanel.dart';

enum EditorState { play, insertLoop1, insertLoop2 }

///Opens the song to edit its sounds, loop and speed
Future<void> openSong(BuildContext context, JamTrack track) async {
  SetlistPlayerState.instance().stop();
  await Navigator.of(context, rootNavigator: true)
      .push(MaterialPageRoute(builder: (context) => AudioEditor(track)));
  TrackData().saveTracks();
}

///A song with its own sounds replaces the current sound when it plays.
///Returns false if the user wants to keep the current one.
Future<bool> confirmSongSounds(BuildContext context, JamTrack track) async =>
    !track.automation.hasSounds || await confirmUnsavedChanges(context);

class AudioEditor extends StatefulWidget {
  final JamTrack track;
  const AudioEditor(this.track, {Key? key}) : super(key: key);
  @override
  State createState() => _AudioEditorState();
}

class _AudioEditorState extends State<AudioEditor>
    with SingleTickerProviderStateMixin {
  WaveformData? wfData;
  AudioWaveformDecoder decoder = AudioWaveformDecoder();
  late AutomationController automation;

  late final TabController controller = TabController(length: 3, vsync: this);

  NuxDevice device = NuxDeviceControl.instance().device;

  int currentSample = 0;
  bool pageLeft = false;
  int latency = SharedPrefs().getInt(SettingsKeys.latency, 0);

  //screen stuff
  double _samplesPerPixel = 0, _msPerSample = 0;

  //stuff for inserting
  EditorState state = EditorState.play;
  //which markers are on the song, none for the speed
  AutomationEventType? showType = AutomationEventType.preset;

  String _resolvedPath = "";

  @override
  void initState() {
    super.initState();

    automation = AutomationController(widget.track, widget.track.automation);
    WidgetsFlutterBinding.ensureInitialized();

    if (AppThemeConfig.allowRotation) {
      SystemChrome.setPreferredOrientations(
          [DeviceOrientation.portraitUp, DeviceOrientation.portraitDown]);
    }

    device = NuxDeviceControl.instance().device;

    decodeAudio(widget.track.path);
    automation.setAudioFile(widget.track.path, 4);

    automation.positionStream.listen(playPositionUpdate);
    automation.playerStateStream.listen(playerStateUpdate);
    //automation.eventStream.listen(eventUpdate);

    controller.addListener(() {
      if (controller.indexIsChanging) return;
      showType = switch (controller.index) {
        0 => AutomationEventType.preset,
        1 => AutomationEventType.loop,
        _ => null,
      };
      automation.selectedEvent = null;
      setState(() {});
    });
    //the name of the current preset is on the screen
    NuxDeviceControl.instance().presetNameNotifier.addListener(_refresh);
  }

  @override
  void dispose() {
    NuxDeviceControl.instance().presetNameNotifier.removeListener(_refresh);
    controller.dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  Future decodeAudio(String path) async {
    print("Audio path $path");
    _resolvedPath = await SourceResolver.getSourceUrl(path);
    print("Resolved path $_resolvedPath");

    bool legacy = Platform.isAndroid &&
        SharedPrefs().getInt(SettingsKeys.legacyDecoder, 0) != 0;
    await decoder.open(_resolvedPath, legacy);

    decoder.decode(() {
      wfData = WaveformData(maxValue: 1, data: decoder.samples);
    }, () {
      if (pageLeft) {
        freeDecoder();
        return false;
      }
      wfData!.setUpdate();
      _refresh();
      return true;
    }, () {
      //final update
      wfData!.setReady();
      _refresh();
      freeDecoder();
    });
  }

  void freeDecoder() {
    SourceResolver.releaseUrl(widget.track.path, _resolvedPath);
  }

  int sampleToMs(int sample) {
    var percentage = sample / wfData!.data.length;
    return (percentage * decoder.duration * 1000).round();
  }

  void playFrom(int sample) {
    automation.seek(Duration(milliseconds: sampleToMs(sample)));
    if (automation.playing == false) automation.play();
  }

  void playPositionUpdate(Duration position) {
    if (!mounted) return;
    setState(() {
      var posMs = max(position.inMilliseconds - latency, 0);
      currentSample = (decoder.samples.length *
              (posMs / automation.duration.inMilliseconds))
          .floor();
    });
  }

  void playerStateUpdate(PlayerState state) {
    //just refresh state so the play button is correct
    _refresh();
  }

  void timingData(double samplesPerPixel, double msPerSample) {
    _samplesPerPixel = samplesPerPixel;
    _msPerSample = msPerSample;
  }

  void stepLeft() {
    var event = automation.selectedEvent;
    if (event == null) return;
    var subtract =
        Duration(milliseconds: (_samplesPerPixel / _msPerSample).ceil());
    if (event.eventTime > subtract) {
      event.eventTime -= subtract;
    } else {
      event.eventTime = const Duration(milliseconds: 0);
    }

    automation.sortEvents();
    setState(() {});
  }

  void stepRight() {
    var event = automation.selectedEvent;
    if (event == null) return;
    var subtract =
        Duration(milliseconds: (_samplesPerPixel / _msPerSample).ceil());
    var songLength = automation.duration;
    if (event.eventTime < songLength - subtract) {
      event.eventTime += subtract;
    } else {
      event.eventTime = songLength;
    }

    automation.sortEvents();
    setState(() {});
  }

  ///What you hear at this moment, Bluetooth delay taken into account
  Duration get _spot {
    final position = automation.player.position.inMilliseconds;
    return Duration(milliseconds: max(position - latency, 0));
  }

  String _time(Duration d) => SetlistPlayerState.instance().getMMSS(d);

  void editMarker(AutomationEvent event) {
    if (event.type != AutomationEventType.preset) return;
    final isStart = event == automation.initialEvent;
    EventEditor(
      event: event,
      noneOption: isStart,
      title:
          isStart ? "Sound at the start" : "Sound at ${_time(event.eventTime)}",
      onDelete: isStart ? null : () => automation.removeEvent(event),
    ).buildDialog(context).then((value) => _refresh());
  }

  void chooseSound() async {
    //stay at this spot while choosing
    await automation.player.pause();
    if (!mounted) return;
    final preset = await showDialog(
      context: context,
      builder: (context) =>
          SelectPresetDialog().buildDialog(context, noneOption: false),
    );
    if (preset == null || !mounted) return;
    if (!await confirmUnsavedChanges(context)) return;
    if (device.isPresetSupported(preset)) device.presetFromJson(preset, null);
    _refresh();
  }

  void setSoundHere() {
    final uuid = NuxDeviceControl.instance().presetUUID;
    final spot = _spot;

    //one marker per spot: replace the one that is already there
    const near = 500;
    AutomationEvent? event;
    if (spot.inMilliseconds < near) {
      event = automation.initialEvent;
    } else {
      for (final e in automation.events) {
        if (e.type == AutomationEventType.preset &&
            (e.eventTime - spot).inMilliseconds.abs() < near) event = e;
      }
    }
    event ??= automation.addEvent(spot, AutomationEventType.preset);
    event.setPresetUuid(uuid);
    _refresh();
  }

  void useLoopPoints(bool enable) {
    automation.useLoopPoints = enable;
    if (!automation.hasLoopPoints()) state = EditorState.insertLoop1;
    setState(() {});
  }

  AutomationEventType? showEventType() {
    if (showType == AutomationEventType.loop &&
        (!automation.loopEnable || !automation.useLoopPoints)) return null;
    return showType;
  }

  @override
  Widget build(BuildContext context) {
    return NestedWillPopScope(
      onWillPop: () async {
        pageLeft = true;
        await automation.dispose();
        //revert back to orientation change
        if (AppThemeConfig.allowRotation) {
          SystemChrome.setPreferredOrientations([
            DeviceOrientation.portraitUp,
            DeviceOrientation.portraitDown,
            DeviceOrientation.landscapeLeft,
            DeviceOrientation.landscapeRight
          ]);
        }

        return true;
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.track.name,
              maxLines: 3, style: const TextStyle(fontSize: 16)),
          bottom: TabBar(
            controller: controller,
            tabs: const [
              Tab(text: "Sounds"),
              Tab(text: "Loop"),
              Tab(text: "Speed"),
            ],
          ),
        ),
        body: Column(children: [
          Expanded(
              flex: 3,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  PaintedWaveform(
                    sampleData: wfData,
                    currentSample: currentSample,
                    automation: automation,
                    onTimingData: timingData,
                    showType: showEventType(),
                    channelColors: device.presets[0].channelColorsList,
                    onEventTap: editMarker,
                    onEventSelectionChanged: () {
                      setState(() {});
                    },
                    onWaveformTap: (sample) {
                      switch (state) {
                        case EditorState.play:
                          playFrom(sample);
                          break;
                        case EditorState.insertLoop1:
                          setState(() {
                            state = EditorState.insertLoop2;
                            automation.addEvent(
                                Duration(milliseconds: sampleToMs(sample)),
                                AutomationEventType.loop);
                          });
                          break;
                        case EditorState.insertLoop2:
                          setState(() {
                            state = EditorState.play;
                            automation.useLoopPoints = true;
                            automation.addEvent(
                                Duration(milliseconds: sampleToMs(sample)),
                                AutomationEventType.loop);
                          });
                          break;
                      }
                    },
                  ),
                  if (state != EditorState.play)
                    ColoredBox(
                        color: Colors.grey[700]!,
                        child: Padding(
                          padding: const EdgeInsets.all(8.0),
                          child: Text(state == EditorState.insertLoop1
                              ? "Tap where the loop starts"
                              : "Tap where the loop ends"),
                        ))
                ],
              )),
          //Playback controls
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              MaterialButton(
                onPressed: () {
                  automation.rewind();
                  setState(() {
                    currentSample = 0;
                  });
                },
                height: 70,
                child: const Icon(
                  Icons.skip_previous,
                  color: Colors.white,
                  size: 50,
                ),
              ),
              MaterialButton(
                onPressed: () {
                  automation.playPause();
                },
                height: 70,
                child: Icon(
                  automation.playerState.playing == false ||
                          automation.playerState.processingState ==
                              ProcessingState.completed
                      ? Icons.play_arrow
                      : Icons.pause,
                  color: Colors.white,
                  size: 50,
                ),
              ),
              MaterialButton(
                onPressed: automation.selectedEvent == null ? null : stepLeft,
                height: 70,
                child: Icon(
                  Icons.chevron_left,
                  color: automation.selectedEvent == null
                      ? Colors.grey[700]
                      : Colors.white,
                  size: 60,
                ),
              ),
              MaterialButton(
                onPressed: automation.selectedEvent == null ? null : stepRight,
                height: 70,
                child: Icon(
                  Icons.chevron_right,
                  color: automation.selectedEvent == null
                      ? Colors.grey[700]
                      : Colors.white,
                  size: 60,
                ),
              ),
            ],
          ),
          Expanded(
              flex: 2,
              child: IndexedStack(
                index: state == EditorState.play ? 0 : 1,
                alignment: Alignment.center,
                children: [
                  TabBarView(
                    controller: controller,
                    physics: const NeverScrollableScrollPhysics(),
                    children: [
                      SoundsPanel(
                        soundName: NuxDeviceControl.instance().presetName,
                        position: _time(_spot),
                        onChooseSound: chooseSound,
                        onSetHere: wfData == null ||
                                NuxDeviceControl.instance().presetUUID.isEmpty
                            ? null
                            : setSoundHere,
                      ),
                      LoopPanel(
                        automation: automation,
                        onUseLoopPoints: useLoopPoints,
                        onLoopEnable: (value) {
                          setState(() {
                            automation.loopEnable = value ?? false;
                          });
                        },
                        onLoopTimes: (value) {
                          setState(() {
                            automation.loopTimes = value;
                          });
                        },
                      ),
                      SpeedPanel(
                        semitones: automation.pitch,
                        speed: automation.speed,
                        onSpeedChanged: (speed) {
                          setState(() {
                            automation.speed = speed;
                            automation.setSpeed(speed);
                          });
                        },
                        onSemitonesChanged: (semitones) {
                          setState(() {
                            automation.pitch = semitones;
                            automation.setPitch(semitones);
                          });
                        },
                      ),
                    ],
                  ),
                  ElevatedButton(
                    child: const Text("Cancel"),
                    onPressed: () {
                      if (state == EditorState.insertLoop1 ||
                          state == EditorState.insertLoop2) {
                        automation.removeAllLoopEvents();
                      }

                      state = EditorState.play;
                      setState(() {});
                    },
                  )
                ],
              )),
        ]),
      ),
    );
  }
}
