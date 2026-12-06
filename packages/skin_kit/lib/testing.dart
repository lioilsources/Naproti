/// Test helpers for skin_kit: a minimal valid world pack (specs/pack.md) built in memory with tiny images,
/// so a game can be pumped in any world before @L40S delivers its art.
///
/// Not exported from `skin_kit.dart`; import `package:skin_kit/testing.dart` in tests only.
library;

import 'dart:convert';
import 'dart:io' show zlib;
import 'dart:typed_data';

import 'src/source.dart' show MemoryPackSource;
export 'src/source.dart' show MemoryPackSource;

/// Roles of each team (NAPROTI_PLAN 9.2).
const syntheticTeamRoles = ['pawn', 'runner', 'heavy', 'sage', 'queen', 'king'];

/// Flat image slots the games ask for (`Skin.image`), board and props of 9.2 and the extra props of single games.
const syntheticImageSlots = [
  'board.light', 'board.dark', 'board.line', 'board.pit', 'board.edge', 'board.table', //
  'props.ball', 'props.bat', 'props.puck', 'props.marble', 'props.stone', 'props.can', //
  'props.fish_s', 'props.fish_m', 'props.fish_l', 'props.button', 'props.coin', 'props.dart', //
  'props.domino', 'props.food', 'props.match', 'props.pin', 'props.pool_cue', 'puzzle.picture',
];

/// Dice types with a sheet in the synthetic pack and their face counts.
const syntheticDice = {'d4': 4, 'd6': 6, 'd8': 8, 'd10': 10, 'd12': 12, 'd20': 20};

/// Files of a minimal valid pack of [worldId]: 14 characters (L2 figures with a one-page atlas and `idle`/`hop`
/// clips when [l2] is true, else L1 stills), L1 portraits, every image slot of [syntheticImageSlots] and L2 dice.
/// Every image is a [px] × [px] solid PNG, so the pack decodes fast and weighs a few kilobytes.
/// No audio: the games fall back to the code placeholders.
Map<String, Uint8List> syntheticPackFiles(String worldId, {bool l2 = true, int px = 4}) {
  final files = <String, Uint8List>{};
  Uint8List json(Object o) => Uint8List.fromList(utf8.encode(jsonEncode(o)));

  final cast = <Map<String, String>>[
    for (final team in ['a', 'b'])
      for (final role in syntheticTeamRoles) {'id': '${worldId}_${team}_$role', 'team': team, 'role': role},
    {'id': '${worldId}_critter', 'team': '', 'role': 'critter'},
    {'id': '${worldId}_racer', 'team': '', 'role': 'racer'},
  ];
  final tiers = <String, String>{};
  final portraits = <String, String>{};
  for (var i = 0; i < cast.length; i++) {
    final id = cast[i]['id']!;
    final color = _palette[i % _palette.length];
    tiers[id] = l2 ? 'L2' : 'L1';
    portraits[id] = 'L1';
    files['figures/$id/still.png'] = solidPng(px, px, color);
    files['figures/$id/figure.json'] = json({
      'tier': l2 ? 'L2' : 'L1',
      'class': 'A',
      'pivot': [0.5, 0.95],
      'size': [px, px],
      'fps': 12,
      if (l2) ...{
        'pages': 1,
        'grid': [2, 1],
        'clips': {
          'idle': {'frames': [0, 1], 'loop': true},
          'hop': {'frames': [1], 'loop': false},
        },
      },
    });
    if (l2) files['figures/$id/atlas_0.png'] = solidPng(px * 2, px, color);
    files['portraits/$id/still.png'] = solidPng(px, px, color);
    files['portraits/$id/portrait.json'] = json({
      'tier': 'L1',
      'class': 'P1',
      'size': [px, px],
    });
  }

  final slots = <String, String>{};
  for (var i = 0; i < syntheticImageSlots.length; i++) {
    final slot = syntheticImageSlots[i];
    final path = '${slot.replaceFirst('.', '/')}.png';
    slots[slot] = path;
    files[path] = solidPng(px, px, _palette[i % _palette.length]);
  }

  for (final e in syntheticDice.entries) {
    // Four roll frames, then one frame per face; one atlas page of cols × rows.
    final frames = 4 + e.value;
    const cols = 8;
    final rows = (frames + cols - 1) ~/ cols;
    slots['dice.${e.key}'] = 'dice/${e.key}/dice.json';
    files['dice/${e.key}/atlas_0.png'] = solidPng(px * cols, px * rows, 0xFFEEEEEE);
    files['dice/${e.key}/dice.json'] = json({
      'size': [px, px],
      'fps': 12,
      'pages': 1,
      'grid': [cols, rows],
      'roll': [0, 1, 2, 3],
      'faces': {
        for (var f = 1; f <= e.value; f++) '$f': [3 + f],
      },
    });
  }

  files['world.json'] = json({
    'id': worldId,
    'version': 1,
    'density': '1x',
    'teams': {
      'a': {'color': '#F2EDE4'},
      'b': {'color': '#D2553F'},
    },
    'cast': cast,
    'tiers': tiers,
    'portraits': portraits,
    'slots': slots,
    'materials': {'board': 'synthetic', 'edge': 'synthetic'},
  });
  return files;
}

/// [syntheticPackFiles] as a pack source for `Skin.open`.
MemoryPackSource syntheticPack(String worldId, {bool l2 = true, int px = 4}) =>
    MemoryPackSource(syntheticPackFiles(worldId, l2: l2, px: px));

const _palette = [0xFFE57373, 0xFF81C784, 0xFF64B5F6, 0xFFFFD54F, 0xFFBA68C8, 0xFF4DB6AC, 0xFFA1887F];

/// A [w] × [h] PNG filled with the ARGB colour [argb] (8-bit RGBA, no filtering).
Uint8List solidPng(int w, int h, int argb) {
  final row = Uint8List(1 + w * 4);
  for (var x = 0; x < w; x++) {
    row[1 + x * 4] = (argb >> 16) & 0xFF;
    row[2 + x * 4] = (argb >> 8) & 0xFF;
    row[3 + x * 4] = argb & 0xFF;
    row[4 + x * 4] = (argb >> 24) & 0xFF;
  }
  final raw = BytesBuilder();
  for (var y = 0; y < h; y++) {
    raw.add(row);
  }
  final ihdr = ByteData(13)
    ..setUint32(0, w)
    ..setUint32(4, h)
    ..setUint8(8, 8) // bit depth
    ..setUint8(9, 6); // colour type RGBA; compression, filter, interlace = 0
  final out = BytesBuilder()..add(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
  _chunk(out, 'IHDR', ihdr.buffer.asUint8List());
  _chunk(out, 'IDAT', Uint8List.fromList(zlib.encode(raw.takeBytes())));
  _chunk(out, 'IEND', Uint8List(0));
  return out.takeBytes();
}

void _chunk(BytesBuilder out, String type, Uint8List data) {
  final typeBytes = ascii.encode(type);
  final len = ByteData(4)..setUint32(0, data.length);
  out.add(len.buffer.asUint8List());
  out.add(typeBytes);
  out.add(data);
  final crc = ByteData(4)..setUint32(0, _crc32([...typeBytes, ...data]));
  out.add(crc.buffer.asUint8List());
}

int _crc32(List<int> bytes) {
  var c = 0xFFFFFFFF;
  for (final b in bytes) {
    c ^= b;
    for (var k = 0; k < 8; k++) {
      c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
    }
  }
  return c ^ 0xFFFFFFFF;
}
