import 'dart:typed_data';

/// Short sound effects packed in one file of 16-bit little-endian PCM.
///
/// Layout: a 4-byte big-endian [magic], the clip count as a little-endian
/// uint32, then for each clip its key, offset and size (three uint32),
/// then the samples. Offsets and sizes are even and point past the index.
class SoundBank {
  /// Reads a bank made by `pack`, checking its [magic] number.
  SoundBank(this._data, {int magic = 0x4c4d5331}) {
    final int bytes = _data.lengthInBytes;
    if (bytes < 8 || _data.getUint32(0) != magic) {
      throw const FormatException('Missing sound bank header');
    }
    int read(int i) => _data.getUint32(i, Endian.little);
    final int end = 8 + 12 * read(4);
    if (end > bytes) {
      throw const FormatException('Truncated sound bank index');
    }
    for (var i = 8; i < end; i += 12) {
      final int key = read(i);
      final int offset = read(i + 4);
      final int size = read(i + 8);
      if (offset < end || offset.isOdd || size < 2 || size.isOdd || offset + size > bytes || _clips.containsKey(key)) {
        throw FormatException('Invalid sound $key');
      }
      _clips[key] = (offset, size);
    }
  }

  /// Packs [clips] of 16-bit PCM into the format read by [SoundBank].
  static Uint8List pack(Map<int, Uint8List> clips, {int magic = 0x4c4d5331}) {
    final int indexEnd = 8 + 12 * clips.length;
    final int total = clips.values.fold(indexEnd, (sum, pcm) => sum + pcm.length + pcm.length % 2);
    final data = ByteData(total)
      ..setUint32(0, magic)
      ..setUint32(4, clips.length, Endian.little);
    var offset = indexEnd;
    var i = 8;
    final Uint8List bytes = data.buffer.asUint8List();
    for (final MapEntry(:key, value: pcm) in clips.entries) {
      data
        ..setUint32(i, key, Endian.little)
        ..setUint32(i + 4, offset, Endian.little)
        ..setUint32(i + 8, pcm.length, Endian.little);
      bytes.setRange(offset, offset + pcm.length, pcm);
      offset += pcm.length + pcm.length % 2;
      i += 12;
    }
    return bytes;
  }

  final ByteData _data;
  final _clips = <int, (int, int)>{};

  /// The keys of every clip.
  Iterable<int> get keys => _clips.keys;

  /// Whether the bank has a clip for [key].
  bool contains(int key) => _clips.containsKey(key);

  /// The samples of [key], without copying.
  Uint8List pcm(int key) {
    final (int offset, int size) = _clips[key]!;
    return _data.buffer.asUint8List(_data.offsetInBytes + offset, size);
  }
}

/// Plays 16-bit PCM faster (higher) or slower (lower) and louder or softer,
/// with linear interpolation. Useful for a beep that rises as a target
/// gets closer.
Uint8List resamplePcm16(Uint8List pcm, {double speed = 1, double gain = 1}) {
  final sample = ByteData.sublistView(pcm);
  final int count = sample.lengthInBytes ~/ 2;
  final result = ByteData((count / speed).ceil() * 2);
  for (var i = 0; i < result.lengthInBytes ~/ 2; i++) {
    final double at = i * speed;
    final int n = at.floor();
    if (n >= count) {
      break;
    }
    final int a = sample.getInt16(n * 2, Endian.little);
    final int b = n + 1 >= count ? 0 : sample.getInt16(n * 2 + 2, Endian.little);
    final int v = ((a + (b - a) * (at - n)) * gain).round().clamp(-32768, 32767);
    result.setInt16(i * 2, v, Endian.little);
  }
  return result.buffer.asUint8List();
}

/// Sound effects on independent layers, such as the interface, the field
/// and jingles. A new sound on a layer supersedes the one still loading
/// there. Disabling the effects stops everything at once.
class SoundChannels<L extends Enum> {
  /// Channels for each of [layers], playing clips from the bank given by [load].
  SoundChannels(List<L> layers, {required this.load, required this.emit, required this.stop}) : _tickets = List.filled(layers.length, 0);

  /// Loads the bank, once, on first use.
  final Future<SoundBank> Function() load;

  /// Plays [pcm] on [layer].
  final Future<void> Function(L layer, Uint8List pcm) emit;

  /// Stops every sound.
  final Future<void> Function() stop;
  late final Future<SoundBank> _bank = load();
  final List<int> _tickets;
  bool _enabled = true;
  bool _playing = false;

  /// Whether sounds play. Turning them off stops those playing.
  bool get enabled => _enabled;
  set enabled(bool value) {
    _enabled = value;
    if (value) {
      return;
    }
    for (var i = 0; i < _tickets.length; i++) {
      _tickets[i]++;
    }
    if (!_playing) {
      return;
    }
    _playing = false;
    stop().ignore();
  }

  /// Plays [key] from the bank, optionally transformed by [shape].
  Future<void> play(int key, L layer, {Uint8List Function(Uint8List pcm)? shape}) async {
    if (!_enabled) {
      return;
    }
    final int ticket = ++_tickets[layer.index];
    final SoundBank bank = await _bank;
    if (_tickets[layer.index] != ticket || !_enabled) {
      return;
    }
    _playing = true;
    final Uint8List pcm = bank.pcm(key);
    await emit(layer, shape == null ? pcm : shape(pcm));
  }
}
