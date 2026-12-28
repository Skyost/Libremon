# Audio

Libremon does not depend on an audio plugin. You plug in the player of your choice
(audioplayers, just_audio, flutter_soloud, a platform channel…) behind small interfaces.

## Music

`MusicDirector` plays the track your game wants and nothing else. You describe the wanted
track with `select`, and call `sync` whenever the game state may change it.

```dart
class LoopingOutput implements MusicOutput<String> {
  final player = AudioPlayer(); // from package:audioplayers

  @override
  Future<void> load(String track, String? previous) async {
    await player.stop();
    await player.setReleaseMode(ReleaseMode.loop);
    await player.setSource(AssetSource('music/$track.ogg'));
  }

  @override
  Future<void> pause() => player.pause();
  @override
  Future<void> resume() => player.resume();
  @override
  Future<void> dispose() => player.dispose();
}

final music = MusicDirector<String>(
  LoopingOutput(),
  select: () => battle != null ? 'battle' : mapTracks[currentMap],
)..followLifecycle(); // pause in the background

music.sync(); // after a map change, a battle start…
music.enabled = settings.music;
```

- Calls to the output are serialised by a `PlaybackQueue`: a focus change during loading never
  starts a stale track, and a newer request supersedes queued ones.
- The same track is not reloaded: it pauses and resumes where it was.
- `mood` optionally mixes layered tracks, for example raising the drums when a battle turns
  tense: `music.sync(mood: 2)`.

## Sound banks

`SoundBank` reads short effects packed in one file of 16-bit PCM: one asset to load, and
clips addressed by integer keys. `SoundBank.pack` builds such a file from your clips.

```dart
final bank = SoundBank(await rootBundle.load('assets/sounds.bin'));
final pcm = bank.pcm(Sfx.door.index);
```

`resamplePcm16(pcm, speed: 1.2, gain: .8)` plays a clip higher or lower and louder or softer,
for example a beep that rises as a target gets closer.

## Sound channels

`SoundChannels` plays effects on independent layers. A new sound on a layer supersedes the one
still loading there, and disabling the effects stops everything at once.

```dart
enum Layer { interface, field, jingle }

final sounds = SoundChannels<Layer>(
  Layer.values,
  load: () async => SoundBank(await rootBundle.load('assets/sounds.bin')),
  emit: (layer, pcm) => playPcm(layer.index, pcm),
  stop: stopAllEffects,
);

sounds.play(Sfx.bump.index, Layer.field);
sounds.enabled = settings.soundEffects;
```

## Layered scores

`AdaptiveScore.grid` projects tempo changes onto the intro and repeating section separately. Feed `markers` to the audio backend in PCM frames. Mix the layers at the same sample cursor, splitting buffers at the loop boundary. The backend chooses the gain ramps and applies pending level changes at a marker. `strike` adds a mono PCM16 little-endian voice to a layer without spilling across the loop point.
