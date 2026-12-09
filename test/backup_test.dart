import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:moments/core/text.dart';
import 'package:moments/data/backup/backup_format.dart';
import 'package:moments/data/backup/backup_service.dart';
import 'package:moments/data/repository.dart';

class _MemorySink implements ByteSink {
  final _bytes = BytesBuilder();
  bool closed = false;

  Uint8List get bytes => _bytes.toBytes();

  @override
  Future<void> add(Uint8List bytes) async => _bytes.add(bytes);

  @override
  Future<void> close() async => closed = true;
}

class _MemorySource implements ByteSource {
  _MemorySource(this._data);

  final Uint8List _data;
  int _pos = 0;

  @override
  Future<Uint8List> read(int maxBytes) async {
    final end = min(_pos + maxBytes, _data.length);
    final out = Uint8List.sublistView(_data, _pos, end);
    _pos = end;
    return out;
  }

  @override
  Future<void> close() async {}
}

BackupHeader _header() => BackupHeader.create(
  createdAt: DateTime(2026, 12, 9, 21, 40),
  appVersion: '0.1.0',
  schemaVersion: 6,
  moments: 2,
  items: 3,
  payloadBytes: 5000,
  iterations: 1000, // fast for tests; the app uses defaultKdfIterations
  chunkSize: 1024, // several chunks with small data
);

Uint8List _data(int n, int seed) =>
    Uint8List.fromList([for (var i = 0; i < n; i++) (i * 31 + seed) % 256]);

final _entries = {
  'moments.db': _data(700, 1),
  'media/1': _data(3000, 2), // spans several chunks
  'media/2': Uint8List(0), // empty file
  'voice/7': _data(1024, 3), // exactly one chunk
};

Future<Uint8List> _backup(String password) async {
  final sink = _MemorySink();
  final writer = await BackupWriter.start(sink, _header(), password);
  for (final MapEntry(:key, :value) in _entries.entries) {
    await writer.addEntry(key, value.length, Stream.value(value));
  }
  await writer.finish();
  expect(sink.closed, isTrue);
  return sink.bytes;
}

Future<Map<String, Uint8List>> _restore(Uint8List file, String password) async {
  final reader = await BackupReader.open(_MemorySource(file));
  await reader.unlock(password);
  final out = <String, Uint8List>{};
  await reader.readEntries((name, size) async {
    final sink = _MemorySink();
    out[name] = Uint8List(0);
    return _Collect(sink, (b) => out[name] = b);
  });
  return out;
}

class _Collect implements ByteSink {
  _Collect(this._sink, this._done);

  final _MemorySink _sink;
  final void Function(Uint8List) _done;

  @override
  Future<void> add(Uint8List bytes) => _sink.add(bytes);

  @override
  Future<void> close() async => _done(_sink.bytes);
}

void main() {
  group('backup file', () {
    test('round trip keeps every entry byte for byte', () async {
      final file = await _backup('correct horse');
      final out = await _restore(file, 'correct horse');
      expect(out.keys, _entries.keys);
      for (final name in _entries.keys) {
        expect(out[name], _entries[name], reason: name);
      }
    });

    test('header is readable without the password', () async {
      final reader = await BackupReader.open(
        _MemorySource(await _backup('pw-123456')),
      );
      expect(reader.header.moments, 2);
      expect(reader.header.items, 3);
      expect(reader.header.payloadBytes, 5000);
      expect(reader.header.createdAt, DateTime(2026, 12, 9, 21, 40));
      expect(reader.isUnlocked, isFalse);
    });

    test('content is not stored in plain text', () async {
      final file = await _backup('pw-123456');
      final needle = _entries['media/1']!.sublist(0, 64);
      var found = false;
      for (var i = 0; i + needle.length <= file.length && !found; i++) {
        var same = true;
        for (var j = 0; j < needle.length && same; j++) {
          same = file[i + j] == needle[j];
        }
        found = same;
      }
      expect(found, isFalse);
    });

    test('wrong password is reported, then the right one works', () async {
      final file = await _backup('right password');
      final reader = await BackupReader.open(_MemorySource(file));
      await expectLater(
        reader.unlock('wrong password'),
        throwsA(isA<WrongPasswordException>()),
      );
      await reader.unlock('right password');
      final names = <String>[];
      await reader.readEntries((name, size) async {
        names.add(name);
        return null;
      });
      expect(names, _entries.keys);
    });

    test('a truncated file is detected', () async {
      final file = await _backup('pw-123456');
      final cut = Uint8List.sublistView(file, 0, file.length - 40);
      await expectLater(
        _restore(cut, 'pw-123456'),
        throwsA(isA<BackupFormatException>()),
      );
    });

    test('a changed byte is detected', () async {
      final file = Uint8List.fromList(await _backup('pw-123456'));
      file[file.length - 600] ^= 0x01;
      await expectLater(
        _restore(file, 'pw-123456'),
        throwsA(isA<BackupFormatException>()),
      );
    });

    test('extra bytes after the end are detected', () async {
      final file = await _backup('pw-123456');
      final longer = Uint8List.fromList([...file, 0, 1, 2]);
      await expectLater(
        _restore(longer, 'pw-123456'),
        throwsA(isA<BackupFormatException>()),
      );
    });

    test('other files are refused', () async {
      await expectLater(
        BackupReader.open(_MemorySource(utf8.encode('just a text file'))),
        throwsA(isA<BackupFormatException>()),
      );
      await expectLater(
        BackupReader.open(_MemorySource(Uint8List(0))),
        throwsA(isA<BackupFormatException>()),
      );
    });

    test('an entry with a wrong size is refused while writing', () async {
      final writer = await BackupWriter.start(_MemorySink(), _header(), 'pw');
      await expectLater(
        writer.addEntry('media/1', 10, Stream.value([1, 2, 3])),
        throwsStateError,
      );
    });
  });

  group('restore safety', () {
    test('only known entry names are written', () {
      expect(BackupService.safeEntryPath('moments.db'), 'moments.db');
      expect(BackupService.safeEntryPath('media/12'), 'media/12');
      expect(BackupService.safeEntryPath('stickers/3'), 'stickers/3');
      expect(BackupService.safeEntryPath('voice/9'), 'voice/9');
      expect(BackupService.safeEntryPath('media/../../x'), isNull);
      expect(BackupService.safeEntryPath('/etc/passwd'), isNull);
      expect(BackupService.safeEntryPath('media/1.jpg'), isNull);
      expect(BackupService.safeEntryPath('other/1'), isNull);
    });
  });

  group('reminder', () {
    final now = DateTime(2026, 12, 30);

    test('nothing to back up yet', () {
      expect(
        BackupService.reminderFor(since: null, never: true, now: now),
        isNull,
      );
    });

    test('recent backup: no reminder', () {
      expect(
        BackupService.reminderFor(
          since: now.subtract(const Duration(days: 13)),
          never: false,
          now: now,
        ),
        isNull,
      );
    });

    test('old backup: days since', () {
      final r = BackupService.reminderFor(
        since: now.subtract(const Duration(days: 16)),
        never: false,
        now: now,
      );
      expect(r?.text, 'No backup in 16 days');
    });

    test('never backed up and the first moment is old', () {
      final r = BackupService.reminderFor(
        since: now.subtract(const Duration(days: 20)),
        never: true,
        now: now,
      );
      expect(r?.text, 'No backup yet');
    });
  });

  group('remapNotesJson', () {
    String page(List<Map<String, Object?>> elements) =>
        jsonEncode({'v': 1, 'elements': elements});

    test('rewrites photo, voice and custom sticker ids', () {
      final out = remapNotesJson(
        page([
          {'type': 'photo', 'mediaId': 1, 'y': 0},
          {'type': 'voice', 'voiceId': 2, 'y': 1},
          {'type': 'sticker', 'sticker': 'c:3', 'y': 2},
          {'type': 'sticker', 'sticker': 'o:1F600', 'y': 3},
          {'type': 'text', 'text': 'hi', 'y': 4},
        ]),
        media: {1: 41},
        voice: {2: 42},
        stickers: {3: 43},
      );
      final elements = (jsonDecode(out!) as Map)['elements'] as List;
      expect(elements[0]['mediaId'], 41);
      expect(elements[1]['voiceId'], 42);
      expect(elements[2]['sticker'], 'c:43');
      expect(elements[3]['sticker'], 'o:1F600');
      expect(elements[4]['text'], 'hi');
    });

    test('drops elements whose file is missing, keeps placeholders', () {
      final out = remapNotesJson(
        page([
          {'type': 'photo', 'mediaId': 9},
          {'type': 'photo', 'mediaId': null, 'ph': true},
        ]),
        media: const {},
        voice: const {},
        stickers: const {},
      );
      final elements = (jsonDecode(out!) as Map)['elements'] as List;
      expect(elements, hasLength(1));
      expect(elements.single['ph'], isTrue);
    });

    test('empty notes stay empty', () {
      expect(remapNotesJson(null, media: {}, voice: {}, stickers: {}), isNull);
    });
  });

  group('formatting', () {
    test('bytes', () {
      expect(formatBytes(512), '512 B');
      expect(formatBytes(1536), '1.5 KB');
      expect(formatBytes(650 * 1024 * 1024), '650 MB');
      expect(formatBytes((1.2 * 1024 * 1024 * 1024).round()), '1.2 GB');
    });

    test('counts', () {
      expect(formatCount(7), '7');
      expect(formatCount(1204), '1,204');
      expect(formatCount(1234567), '1,234,567');
    });
  });
}
